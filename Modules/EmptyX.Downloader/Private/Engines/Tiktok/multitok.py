import requests
from parsel import Selector
import argparse
import os
from rich.progress import Progress, SpinnerColumn, BarColumn, TextColumn, DownloadColumn, TransferSpeedColumn, TimeRemainingColumn
from rich.console import Console
from rich.theme import Theme
from rich.panel import Panel
from rich.live import Live
from concurrent import futures
import re
import json
import jmespath
import time as time_module
from dataclasses import dataclass, field
from rich import box

# -----------------------------------------------------------------------------
# EXVS THEME & CONSOLE SETUP
# -----------------------------------------------------------------------------
custom_theme = Theme({
    "info": "dim cyan",
    "warning": "magenta",
    "error": "bold red",
    "success": "green"
})
# Disable legacy Windows mode to use VT100 sequences with proper Unicode
console = Console(theme=custom_theme, legacy_windows=False)

parser = argparse.ArgumentParser(description="Multitok: A simple script that downloads TikTok videos concurrently.")
watermark_group = parser.add_mutually_exclusive_group()
parser.add_argument("--links", default="links.txt", help="The path to the .txt file that contains the TikTok links. (Default: links.txt)")
watermark_group.add_argument("--no-watermark", action="store_true", help="Download videos without watermarks. (Default)")
watermark_group.add_argument("--watermark", action="store_true", help="Download videos with watermarks.")
parser.add_argument("--workers", default=3, help="Number of concurrent downloads. (Default: 3)", type=int)
parser.add_argument("--api-version", choices=['v1', 'v2', 'v3'], default='v2', help="API version to use for downloading videos. (Default: v2)")
parser.add_argument("--save-metadata", action="store_true", help="Write video metadata to file if specified.")
parser.add_argument("--skip-existing", action="store_true", help="Skip downloading videos that already exist.")
parser.add_argument("--no-folders", action="store_true", help="Download all videos to the current directory without creating user folders.")
parser.add_argument("--output-dir", default=".", help="Specify the output directory for downloads. (Default: current directory)")
args = parser.parse_args()

headers = {
'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/58.0.3029.110 Safari/537.3'
}

# Global Progress Manager (EXVS Style)
# We use a single global progress instance to manage concurrent tasks cleanly.
progress = Progress(
    SpinnerColumn(spinner_name="dots", style="bold cyan"),
    TextColumn("[bold blue]{task.description}"),
    BarColumn(bar_width=30, style="dim white", complete_style="green", finished_style="bold green"),
    DownloadColumn(),
    TextColumn(" "),
    TransferSpeedColumn(),
    TextColumn(" "),
    TimeRemainingColumn(),
    console=console,
    transient=False, # Keep inside panel
    expand=True      # Fill the panel width
)

# -----------------------------------------------------------------------------
# DOWNLOAD STATISTICS TRACKER
# -----------------------------------------------------------------------------
@dataclass
class DownloadStats:
    """Track download progress for summary display."""
    files_downloaded: int = 0
    bytes_transferred: int = 0
    files_skipped: int = 0
    files_failed: int = 0
    start_time: float = field(default_factory=time_module.time)
    
    def elapsed(self) -> float:
        return time_module.time() - self.start_time
    
    def to_json(self) -> str:
        return json.dumps({
            "downloaded": self.files_downloaded,
            "skipped": self.files_skipped,
            "failed": self.files_failed,
            "bytes": self.bytes_transferred,
            "seconds": round(self.elapsed(), 1)
        })

stats = DownloadStats()

def extract_video_id(url):
    if 'vm.tiktok.com' in url:
        response = requests.get(url, headers=headers)
        url = response.url

    username_pattern = r"@([A-Za-z0-9_.]+)"
    content_type_pattern = r"/(video|photo)/(\d+)"

    username_match = re.search(username_pattern, url)
    if not username_match:
        # Fallback or error handling if pattern fails (e.g. redirect URL invalid)
        return "Unknown", "00000", "video"
        
    username = username_match.group(0)

    content_type_match = re.search(content_type_pattern, url)
    content_type = content_type_match.group(1) if content_type_match else "video"
    video_id = content_type_match.group(2) if content_type_match else "00000"

    return username, video_id, content_type


def extract_metadata(url):
    response = requests.get(url, headers=headers)
    html = Selector(response.text)
    try:
        data_text = html.xpath('//*[@id="__UNIVERSAL_DATA_FOR_REHYDRATION__"]/text()').get()
        if not data_text:
             return {}
        account_data = json.loads(data_text)
        data = account_data["__DEFAULT_SCOPE__"]["webapp.video-detail"]["itemInfo"]["itemStruct"]
        
        expression = """
        {
            id: id,
            description: desc,
            createTime: createTime,
            video: video.{height: height, width: width, duration: duration, ratio: ratio, bitrate: bitrate, format: format, codecType: codecType, definition: definition},
            author: author.{id: id, uniqueId: uniqueId, nickname: nickname, signature: signature},
            music: music.{id: id, title: title, authorName: authorName, duration: duration},
            stats: stats,
            suggestedWords: suggestedWords,
            diversificationLabels: diversificationLabels,
            contents: contents[].{textExtra: textExtra[].{hashtagName: hashtagName}}
        }
        """
        parsed_data = jmespath.search(expression, data)
        return parsed_data
    except Exception:
        return {}


def downloader(file_name, link, response, extension):
    file_size = int(response.headers.get("content-length", 0))
    username, _ , content_type = extract_video_id(link)

    if args.no_folders:
        folder_name = args.output_dir
        file_name = f"{username}_{file_name}"
    else:
        folder_name = os.path.join(args.output_dir, username)
        if not os.path.exists(folder_name):
            os.makedirs(folder_name)
            # EXVS: Serene logging handled by main process, avoid clutter here
            # console.log(f"Folder created: {folder_name}")

    file_path = os.path.join(folder_name, f"{file_name}.{extension}")
    
    if os.path.exists(file_path) and args.skip_existing:
        # EXVS: Track skip + subtle log
        stats.files_skipped += 1
        return  # Silent skip for cleaner output

    # EXVS: Add task to the shared progress instance
    # " " (cloud download) icon
    # Shorten filename for display (e.g. username_ID -> ID... or just username)
    # We'll use just the ID if we can parse it, or truncate
    display_name = file_name
    if len(display_name) > 25:
        display_name = display_name[:12] + "..." + display_name[-8:]
        
    task_id = progress.add_task(f" {display_name}", total=file_size)
    
    try:
        with open(file_path, 'wb') as file:
            for data in response.iter_content(chunk_size=1024):
                size = file.write(data)
                progress.update(task_id, advance=size)
        # Track successful download
        stats.files_downloaded += 1
        stats.bytes_transferred += file_size
    except Exception as e:
        stats.files_failed += 1
        console.print(f" [bold red][/] Error downloading {file_name}: {e}")
    finally:
        # Ensure task is marked complete or removed to free up UI space if needed, 
        # but transient=False keeps it. We might want to clear it if strict serentity needed.
        # For now, keeping history is good.
        pass

    if args.save_metadata and content_type != "photo":
        if args.no_folders:
            metadata_path = os.path.join(args.output_dir, "metadata")
        else:
            metadata_path = os.path.join(folder_name, "metadata")

        if not os.path.exists(metadata_path):
            os.makedirs(metadata_path)

        metadata = extract_metadata(link)

        metadata_file_path = os.path.join(metadata_path, f"{file_name}.json")
        with open(metadata_file_path, 'w', encoding='utf-8') as f:
            json.dump(metadata, f, indent=4, ensure_ascii=False)

def download_v3(link):
    headers = {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:131.0) Gecko/20100101 Firefox/131.0',
    'Accept': '*/*',
    'Accept-Language': 'en-US,en;q=0.5',
    'HX-Request': 'true',
    'HX-Trigger': 'search-btn',
    'HX-Target': 'tiktok-parse-result',
    'HX-Current-URL': 'https://tiktokio.com/',
    'Content-Type': 'application/x-www-form-urlencoded',
    'Origin': 'https://tiktokio.com',
    'Connection': 'keep-alive',
    'Referer': 'https://tiktokio.com/'
    }


    _, file_name, content_type = extract_video_id(link)

    with requests.Session() as s:
        try:
            r = s.get("https://tiktokio.com/", headers=headers)

            selector = Selector(text=r.text)

            prefix = selector.css('input[name="prefix"]::attr(value)').get()

            data = {
                'prefix': prefix,
                'vid': link,
            }

            response = requests.post('https://tiktokio.com/api/v1/tk-htmx', headers=headers, data=data)

            selector = Selector(text=response.text)

            if content_type == "video":
                download_link_index = 2 if args.watermark else 0
                download_links_list = selector.css('div.tk-down-link a::attr(href)').getall()
                
                # 󰅚 SAFETY: Validate link list before accessing index (Lesson 018)
                if not download_links_list or len(download_links_list) <= download_link_index:
                    stats.files_failed += 1
                    console.print(f"  [dim red]󰅚[/] [dim]No download links found: {link[:50]}...[/]")
                    with open("errors.txt", 'a') as f:
                        f.write(f"{link}\n")
                    return
                
                download_link = download_links_list[download_link_index]
                if not download_link or not str(download_link).startswith("http"):
                    stats.files_failed += 1
                    console.print(f"  [dim red]󰅚[/] [dim]Invalid download URL: {link[:50]}...[/]")
                    with open("errors.txt", 'a') as f:
                        f.write(f"{link}\n")
                    return

                response = s.get(download_link, stream=True, headers=headers)

                downloader(file_name, link, response, extension="mp4")
            else:
                download_links = selector.xpath('//div[@class="media-box"]/img/@src').getall()
                
                for index, download_link in enumerate(download_links):
                    response = s.get(download_link, stream=True, headers=headers)
                    downloader(f"{file_name}_{index}", link, response, extension="jpeg")

        except Exception as e:
            console.print(f" [bold red][/] Error: {link} - {str(e)}")
            with open("errors.txt", 'a') as error_file:
                error_file.write(link + "\n")

def download_v2(link):
    headers = {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:126.0) Gecko/20100101 Firefox/126.0',
    'Sec-Fetch-Site': 'same-origin',
    'Content-Type': 'application/x-www-form-urlencoded',
    'Origin': 'https://musicaldown.com',
    'Connection': 'keep-alive',
    'Referer': 'https://musicaldown.com/en?ref=more',
    }


    _, file_name, content_type = extract_video_id(link)

    with requests.Session() as s:
        try:
            r = s.get("https://musicaldown.com/en", headers=headers)

            selector = Selector(text=r.text)

            token_a = selector.xpath('//*[@id="link_url"]/@name').get()
            token_b = selector.xpath('//*[@id="submit-form"]/div/div[1]/input[2]/@name').get()
            token_b_value = selector.xpath('//*[@id="submit-form"]/div/div[1]/input[2]/@value').get()

            data = {
                token_a: link,
                token_b: token_b_value,
                'verify': '1',
            }

            response = s.post('https://musicaldown.com/download', headers=headers, data=data)

            selector = Selector(text=response.text)

            if content_type == "video":
                watermark = selector.xpath('/html/body/div[2]/div/div[2]/div[2]/a[3]/@href').get()
                no_watermark = selector.xpath('/html/body/div[2]/div/div[2]/div[2]/a[1]/@href').get()

                download_link = watermark if args.watermark else no_watermark

                # 󰅚 SAFETY: Validate link before attempting download (Lesson 018)
                if not download_link or not str(download_link).startswith("http"):
                    stats.files_failed += 1
                    console.print(f"  [dim red]󰅚[/] [dim]Link extraction failed: {link[:50]}...[/]")
                    with open("errors.txt", 'a') as f:
                        f.write(f"{link}\n")
                    return

                response = s.get(download_link, stream=True, headers=headers)

                downloader(file_name, link, response, extension="mp4")
            else:
                download_links = selector.xpath('//div[@class="card-image"]/img/@src').getall()
                
                for index, download_link in enumerate(download_links):
                    response = s.get(download_link, stream=True, headers=headers)
                    downloader(f"{file_name}_{index}", link, response, extension="jpeg")

        except Exception as e:
            console.print(f" [bold red][/] Error: {link} - {str(e)}")
            with open("errors.txt", 'a') as error_file:
                error_file.write(link + "\n")


def download_v1(link):
    headers = {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:107.0) Gecko/20100101 Firefox/107.4',
    'Content-Type': 'application/x-www-form-urlencoded',
    'Origin': 'https://tmate.cc',
    'Connection': 'keep-alive',
    'Referer': 'https://tmate.cc/',
    'Sec-Fetch-Site': 'same-origin',
    }

    _, file_name, content_type = extract_video_id(link)

    with requests.Session() as s:
        try:
            response = s.get("https://tmate.cc/", headers=headers)

            selector = Selector(response.text)
            token = selector.css('input[name="token"]::attr(value)').get()
            data = {'url': link, 'token': token}

            response = s.post('https://tmate.cc/action', headers=headers, data=data).json()["data"]
            
            selector = Selector(text=response)

            if content_type == "video":
                download_link_index = 2 if args.watermark else 0
                download_links_list = selector.css('.downtmate-right.is-desktop-only.right a::attr(href)').getall()
                
                # 󰅚 SAFETY: Validate link list before accessing index (Lesson 018)
                if not download_links_list or len(download_links_list) <= download_link_index:
                    stats.files_failed += 1
                    console.print(f"  [dim red]󰅚[/] [dim]No download links found: {link[:50]}...[/]")
                    with open("errors.txt", 'a') as f:
                        f.write(f"{link}\n")
                    return
                
                download_link = download_links_list[download_link_index]
                if not download_link or not str(download_link).startswith("http"):
                    stats.files_failed += 1
                    console.print(f"  [dim red]󰅚[/] [dim]Invalid download URL: {link[:50]}...[/]")
                    with open("errors.txt", 'a') as f:
                        f.write(f"{link}\n")
                    return

                response = s.get(download_link, stream=True, headers=headers)

                downloader(file_name, link, response, extension="mp4")
            else:
                download_links = selector.css('.card-img-top::attr(src)').getall()
                for index, download_link in enumerate(download_links):
                    response = s.get(download_link, stream=True, headers=headers)

                    downloader(f"{file_name}_{index}", link, response, extension="jpeg")

        except Exception:
            console.print(f" [bold red][/] Error: {link}")
            with open("errors.txt", 'a') as error_file:
                error_file.write(link + "\n")


if __name__ == "__main__":
    with open(args.links, "r", encoding="utf-8-sig") as links:
        content = links.read().strip()
        tiktok_links = [l.strip() for l in content.split("\n") if l.strip()]

    total_links = len(tiktok_links)
    
    download_functions = {
        'v1': download_v1,
        'v2': download_v2,
        'v3': download_v3,
    }

    download_function = download_functions.get(args.api_version)

    if download_function:
        # EXVS: Serene Panel Wrapper with dynamic title
        progress_panel = Panel(
            progress, 
            title=f" [bold cyan]󰇇 Harvest Active[/] · [dim]{total_links} queued[/]", 
            border_style="dim white",
            padding=(1, 2),
            box=box.ROUNDED
        )
        
        # Reduced refresh rate (4 fps) for smoother subprocess output
        with Live(progress_panel, console=console, refresh_per_second=4, transient=True):
            with futures.ThreadPoolExecutor(max_workers=args.workers) as executor:
                executor.map(download_function, tiktok_links)
        
        # ─────────────────────────────────────────────────────────────────────
        # EXVS: Breathable Summary Panel
        # ─────────────────────────────────────────────────────────────────────
        console.print()  # Breathing room
        
        # Calculate human-readable size
        size_mb = stats.bytes_transferred / 1024 / 1024
        size_display = f"{size_mb:.1f} MB" if size_mb < 1024 else f"{size_mb/1024:.2f} GB"
        
        # Build summary content
        summary_lines = [
            f"  [text]Downloaded[/]   [bold success]{stats.files_downloaded}[/] files",
            f"  [text]Total Size[/]   [bold accent]{size_display}[/]",
            f"  [text]Skipped[/]      [dim muted]{stats.files_skipped}[/] (existed)",
            f"  [text]Failed[/]       [dim warning]{stats.files_failed}[/]",
            f"  [text]Duration[/]     [dim muted]{stats.elapsed():.0f}s[/]"
        ]
        
        console.print(Panel(
            "\n".join(summary_lines),
            title=" [bold cyan]󰕮 Harvest Summary[/] ",
            border_style="dim white",
            padding=(1, 2),
            box=box.ROUNDED
        ))
        
        # Machine-readable output for PowerShell integration
        print(f"__EXVS_STATS__:{stats.to_json()}")
