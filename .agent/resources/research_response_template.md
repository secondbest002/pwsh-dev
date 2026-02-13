Gemini Response:
This is a sophisticated challenge. TikTok’s anti-bot measures (Akamai, behavioral analysis, and aggressive fingerprinting) are among the toughest in the industry. For a volume of 10,000+ posts/day, a "naive" Playwright script will get flagged within hours.

Here is the architectural blueprint for a **Heavy Scraping System** designed for stability and evasion.

---

### 1. Proxy Strategy: The "Clean IP" Mandate

**Q: Are Residential Rotating Proxies mandatory?**
**A: Yes, for the discovery phase.**

For TikTok, standard Datacenter IPs are dead on arrival. Even High-Quality ISP Static proxies are risky for *scraping* (reading data) because if one static IP makes 200 requests in an hour, TikTok will flag the subnet.

* **Discovery (Scraping Feed/Profile):** You must use **Residential Rotating Proxies**. You need a new IP for every "session" or every ~50 requests. The IP must look like a generic mobile user on a cellular network.
* **Download (Content Fetching):** You can often get away with **ISP Static Proxies** or even Datacenter proxies here, as TikTok’s CDN (content delivery network) is less strict than the API/Feed endpoints. However, to be safe, route downloads through a cheaper residential pool.

**How to Rotate in Playwright:**
Do not configure the proxy at the global browser level. Configure it at the **Context** level. This allows you to run parallel scraping threads with different IPs inside a single browser instance.

```python
# Conceptual Python Playwright Example
browser = await playwright.chromium.launch(headless=False) # Headless=False often avoids "webdriver" flags

# Create a context with a specific proxy and distinct fingerprint
context = await browser.new_context(
    proxy={
        "server": "http://residential-pool.provider.com:port",
        "username": "user-session-123", # Use session IDs to stick IP if needed
        "password": "pass"
    },
    user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)...", # MUST match the platform
    viewport={"width": 1920, "height": 1080},
    locale="en-US",
    timezone_id="America/New_York" # Timezone MUST match the Proxy IP location
)

page = await context.new_page()
await page.goto("https://www.tiktok.com/@target_profile")

```

---

### 2. Session Management: The "Bot Fleet"

**Q: Logged-Out vs. Bot Fleet?**
**A: Logged-Out is dying. You need a "Guest Fleet."**

* **Risk of Main Account:** **Never** use your main account. If you scrape 10k posts with one cookie, that account is gone.
* **Logged-Out Limitations:** TikTok aggressively restricts logged-out users (Login Wall after scrolling).
* **The Solution: Ephemeral "Guest" Sessions.**
You don't necessarily need 50 *registered* accounts. TikTok allows "Guest" browsing. The strategy is to generate a fresh "Guest" identity (cookies + fingerprint) for every batch of scraping.

**Device Fingerprinting (The "Shadowban" Cause):**
TikTok reads your Canvas hash, WebGL, AudioContext, and Font list. If these don't change or match your User Agent, you get shadowbanned (0 views/results).

* **Tools:** Use `playwright-extra` with the `stealth` plugin.
* **Browser Spoofer:** For high-volume, consider a browser fingerprinting service like **Camo** or specialized browsers like **Adspower/Dolphin{anty}** that integrate with Playwright. They manage the consistent "hardware" signature for you.

---

### 3. Cobalt Scaling & Architecture

**Q: Should I host my own Cobalt?**
**A: Absolutely.**

Public Cobalt instances share IPs. If 100 people scrape TikTok using `co.wuk.sh`, TikTok blocks that server's IP.

**Architecture for Self-Hosted Cobalt:**

1. **Deploy Cobalt via Docker:** Run it on a scalable container service (AWS ECS or a heavy VPS).
2. **Proxy the Cobalt Instance:** Cobalt (internally using `yt-dlp` or custom extractors) needs to route its requests through proxies.
* **Configuration:** You must configure Cobalt's internal HTTP client to use your **Residential Proxy** credentials. If Cobalt tries to fetch the video URL using a Datacenter IP (DigitalOcean/AWS), the download will fail or be throttled.
* *Note:* You can set environment variables in your Docker container for `HTTP_PROXY` / `HTTPS_PROXY` to route Cobalt's traffic.



---

### 4. API Reverse Engineering vs. Headless Browser

**Q: Feasibility of signing requests (X-Gorgon, X-Khronos)?**
**A: Headless is safer for stability; Signing is better for cost.**

* **Direct API (Python Requests):**
* *Pros:* Extremely fast, low CPU usage.
* *Cons:* You need to generate the `X-Gorgon` and `X-Khronos` headers. These algorithms change frequently. You will need to subscribe to a **"Signer Service"** (an API that sells valid signatures) or maintain a reversing team.
* *Verdict:* Unless you are building a SaaS, **stick to Headless (Playwright).** It handles the JS execution and signing naturally.


* **The "Hybrid Interception" Method (Recommended):**
Don't just scrape the DOM (HTML). Use Playwright to *load* the page, wait for the XHR/Fetch response containing the JSON data, and capture that.
1. Load Page with Playwright.
2. Intercept network response to `*/item_list/*` or `*/feed/*`.
3. Extract the JSON directly.
4. This gets you the raw data (10k posts) without parsing complex HTML.



```python
# Playwright Network Interception
async def handle_response(response):
    if "item_list" in response.url:
        data = await response.json()
        # Process your raw JSON data here
        print(f"Captured {len(data['itemList'])} posts")

page.on("response", handle_response)

```

---

### 5. Cookie Farming: The "Warm-up" Protocol

If you decide to use registered accounts (for deeper access), you cannot create them and immediately scrape.

**The "Warm-up" Lifecycle (3-5 Days):**

1. **Day 1 (Manual/Scripted):** Create account. Set profile pic/bio. Scroll the "For You" feed for 10 mins. **Do not search.**
2. **Day 2:** Watch videos for full duration (completion rate matters). Like 1 out of 10 videos. Follow 1-2 verified users.
3. **Day 3:** Resume scrolling. Share a video (copy link).
4. **Day 4:** Ready for *light* scraping (50-100 requests).

**Automation Tip:**
Write a "Humanizer" script that runs randomly on your bot accounts. It should:

* Move mouse in curves (Bezier curves), not straight lines.
* Random pauses (simulate reading comments).
* Vary scroll speed.

### Summary Recommendation

1. **Infrastructure:** * **Discovery:** Playwright + Python (Network Interception).
* **Download:** Self-Hosted Cobalt on Docker.


2. **Proxies:** * **Discovery:** Rotating Residential (Smartproxy/BrightData) - Pay per GB is safer than per IP here.
* **Download:** Datacenter/ISP Proxy (cheaper) linked to Cobalt.


3. **Fingerprinting:** Use `playwright-extra` + `stealth` plugin. Rotate User-Agents and ensure Timezone/Geolocation matches the Proxy IP.

**Would you like me to generate the `docker-compose.yml` for a self-hosted Cobalt instance with Proxy injection?**

Kimi Response:
 I'll conduct a deep technical research dive into TikTok/Douyin's anti-detection systems. This is a complex reverse engineering topic that requires current intelligence on their security mechanisms. 
  Let me search for more specific technical details on TikTok's mobile API limits, device ID farming techniques, and behavioral biometrics.  
   Based on my research, I'll now compile a comprehensive technical deep dive into TikTok/Douyin anti-detection systems. This is cutting-edge reverse engineering intelligence as of early 2026.

---

## **Titanium Level Anti-Detection: TikTok/Douyin Deep Dive**

### **1. Mobile API vs Web API: The Pagination Reality**

**Web API Limits:**
- **Hard cap at ~5,000 videos** per hashtag/profile endpoint 
- Cursor-based pagination stops returning `has_more: true` after the 5,000th item
- This is **server-side enforced** — no header manipulation bypasses it

**Mobile API (Protobuf) Advantages:**
- **Higher limits**: Mobile endpoints (`/aweme/v1/...`) typically allow deeper pagination (10,000–50,000 items depending on endpoint)
- **Richer metadata**: Protobuf responses include `X-Gorgon`, `X-Argus`, `X-Ladon` signed contexts that validate device trust
- **Different rate limits**: Mobile IPs (residential/4G) have distinct throttling buckets vs datacenter IPs

**Emulating Mobile Traffic in Python:**

```python
# Core architecture for Mobile API emulation
import requests
import protobuf
from Crypto.Cipher import AES
from simon import SimonCipher  # For X-Argus encryption

class TikTokMobileAPI:
    def __init__(self, device_profile):
        self.device = device_profile  # Must include: device_id, iid, user_agent
        self.session = requests.Session()
        self._init_tls_fingerprint()  # Critical: Match mobile JA3
        
    def _sign_request(self, params, body=None):
        """
        Generate X-Bogus (web) OR X-Argus/X-Ladon/X-Gorgon (mobile)
        """
        if self.device['platform'] == 'android':
            return self._generate_mobile_signatures(params, body)
        else:
            return self._generate_web_signatures(params)
    
    def _generate_mobile_signatures(self, params, body):
        # X-Argus: Protobuf + Simon Cipher + AES
        # X-Ladon: Device integrity + Session binding
        # X-Gorgon: Request integrity (MD5/SHA chains)
        # X-Khronos: Timestamp (anti-replay)
        pass
```

**Key Insight**: The Mobile API requires **valid device registration** (see Section 4) before signature generation works. You cannot simply generate signatures without a trusted device context.

---

### **2. Signature Generation: 2026 State of the Art**

#### **X-Bogus (Web)**
- **Algorithm**: RC4 encryption + Custom Base64 + MD5 hashing 
- **Components**: 
  - User-Agent string (RC4 key: `[0, 1, 14]`)
  - Timestamp
  - Query parameters MD5
  - Magic number: `536919696`
- **Reliability**: Still functional for web scraping but **heavily rate-limited**

#### **X-Gorgon (Mobile/Web Hybrid)**
- **Purpose**: Request integrity verification
- **Structure**: Hex string containing checksums of URL params, body, and device context
- **Current Status**: Requires live SDK or accurate algorithmic reproduction

#### **X-Argus (Mobile Only)**
- **Complexity**: **Highest** — Uses Chinese SM3 hashing + Simon Cipher (128-bit blocks, 256-bit keys, 72 rounds) + AES-CBC 
- **Input**: Protobuf-serialized device metadata (20+ fields)
- **Critical Fields**:
  - `device_id` (19 digits)
  - `install_id` (paired with device_id)
  - `query_hash` (SM3 of URL params)
  - `body_hash` (SM3 of POST body)
  - `leaks` (device integrity checks)
  - `salt` (derived from `SESSION_SEED`)

#### **X-Ladon (Mobile Only)**
- **Purpose**: Device attestation and anti-tampering
- **Generation**: Tied to `sec_device_id` and hardware attestation

#### **Open Source Solutions (2026 Reliability)**

| Solution | Type | Reliability | Cost |
|----------|------|-------------|------|
| **tiktok-signature** (Node.js/Puppeteer)  | Browser-based SDK injection | **High (95%+)** | Free |
| **Local Algorithm Libraries** (Python/C++) | Pure algorithmic generation | **Medium (60-80%)** | Free |
| **App-RPC Services** | Real device signing | **Very High (99%+)** | $$$ |

**Recommendation**: For "Titanium" level operations, use **tiktok-signature** with local SDK injection :
- Injects TikTok's actual `webmssdk.js` into Puppeteer
- Captures genuine signatures from real SDK execution
- ~80ms per signature
- Supports proxy rotation

```bash
# Deployment
git clone https://github.com/carcabot/tiktok-signature.git
npm install
# Critical: Use residential proxies
PROXY_ENABLED=true PROXY_HOST=residential.proxy:port npm start
```

---

### **3. App-RPC vs Local Generation**

**Local Generation Risks:**
- Algorithm changes break signatures within days/weeks
- ByteDance actively patches leaked algorithms
- Cryptographic seeds (`SESSION_SEED`, `MAGIC_NUM`) rotate
- Device fingerprint inconsistencies (see Section 4)

**App-RPC Architecture (Recommended for Scale):**

```
┌─────────────┐     ┌──────────────┐     ┌─────────────┐
│   Python    │────▶│  Android VM  │────▶│  TikTok API │
│  Scraper    │     │ (Frida/Root) │     │             │
└─────────────┘     └──────────────┘     └─────────────┘
       │                    │
       │                    ▼
       │            ┌──────────────┐
       │            │  Signature   │
       └───────────│   Service    │
                    │ (X-Argus/    │
                    │  X-Ladon/    │
                    │  X-Gorgon)   │
                    └──────────────┘
```

**Implementation:**
- Run modified TikTok APK in Android emulator (LDPlayer, Waydroid) or physical device farm
- Use **Frida** to hook `libsscronet.so` or Java signing methods
- Expose signing endpoint via local HTTP server
- **Pros**: Genuine signatures, valid device context, bypasses algorithm reverse engineering
- **Cons**: Infrastructure complexity, cost per device, maintenance overhead

**Commercial Alternative**: Services like **TikHub**  provide device registration APIs that return valid `device_id` + `cookie` + `user_agent` combinations.

---

### **4. Device ID Farming: The Trust Hierarchy**

TikTok maintains a **device trust score** based on:

| Factor | Weight | Detection Method |
|--------|--------|------------------|
| **device_id + iid pairing** | Critical | Must be generated together via official registration flow |
| **sec_device_id** | High | Secondary device ID with hardware attestation |
| **Install age** | Medium | New devices (<24h) have reduced quotas |
| **Behavioral history** | Medium | Scroll patterns, video watch time |
| **Network reputation** | High | IP quality score, ASN history |

**Valid Device ID Generation:**

**Method A: Algorithmic (Risky)**
- GitHub: `Loukious/TikTokDeviceGenerator`  — Generates 19-digit IDs matching TikTok's format
- **Issue**: Without valid registration API call, these are "orphan" IDs with no server-side trust

**Method B: Registration API (Recommended)**
```python
# TikTok device registration endpoint (mobile)
POST https://log-va.tiktokv.com/service/2/device_register/

Headers:
- User-Agent: com.zhiliaoapp.musically/2022501010...
- X-Argus: {generated}
- X-Gorgon: {generated}

Body (Protobuf):
{
  "magic_tag": "ss_app_log",
  "header": {
    "display_name": "TikTok",
    "package": "com.zhiliaoapp.musically",
    "app_version": "25.1.1",
    "sdk_version": "2.0.0.0",
    "os": "Android",
    "os_version": "12",
    "device_model": "SM-G973N",
    "device_brand": "samsung",
    "resolution": "1080x2400",
    "language": "en",
    "timezone": "8",
    "access": "wifi",
    "mcc_mnc": "46000"
  }
}
```

**Response:**
```json
{
  "device_id": "7556227929396708877",  // 19 digits
  "install_id": "7556227929396708888", // Paired IID
  "server_time": 1707000000,
  "ssid": "..."
}
```

**Trust Farming Strategy:**
1. **Age accounts**: Register devices, let them "warm up" for 24-72h with light browsing
2. **Behavioral seeding**: Watch videos, like content, follow accounts to build history
3. **IP consistency**: Maintain same IP range during warming period
4. **Rotation pool**: Maintain 100-1000 aged device profiles, rotate to distribute quota consumption

---

### **5. Douyin vs TikTok: Behavioral Biometrics Convergence**

**Historical Differences:**
- **Douyin (China)**: Historically stricter on device fingerprinting, required real-name verification, deeper hardware attestation 
- **TikTok (Global)**: Previously more permissive, focused on IP/behavioral detection

**2025-2026 Convergence:**

| Technique | Douyin (CN) | TikTok (Global) | Status |
|-----------|-------------|-----------------|--------|
| **Touch event analysis** | Native | Emulated via mouse tracking | **Active** |
| **Motion sensors** | Gyroscope/Accel | Canvas/WebGL rendering | **Active** |
| **Mouse curve dynamics** | N/A (mobile-first) | **Bezier curve validation** | **New 2025** |
| **Scroll velocity patterns** | Touch velocity | Scroll wheel + touch hybrid | **Active** |
| **Focus/blur timing** | App lifecycle | Tab switching detection | **Active** |

**Critical New Detection (TikTok Global 2025):**

**Mouse Curve Analysis:**
TikTok now validates that mouse movements follow **human-like Bezier curves** rather than linear or instant jumps:
- **Human**: Acceleration/deceleration curves, overshoot corrections, micro-jitter
- **Bot**: Linear interpolation, constant velocity, perfect straight lines

**Implementation for Evasion:**

```python
import numpy as np
from bezier import Curve

def human_like_mouse_move(start, end, duration=1.2):
    """
    Generate control points for Bezier curve mimicking human hand tremor
    """
    # Control points with randomness
    mid_x = (start[0] + end[0]) / 2 + np.random.normal(0, 50)
    mid_y = (start[1] + end[1]) / 2 + np.random.normal(0, 50)
    
    nodes = np.array([
        [start[0], mid_x, end[0]],
        [start[1], mid_y, end[1]]
    ])
    
    curve = Curve(nodes, degree=2)
    points = curve.evaluate_multi(np.linspace(0, 1, int(duration * 60)))
    
    # Add micro-jitter (hand tremor ~8-12Hz)
    jitter_x = np.random.normal(0, 2, points.shape[1])
    jitter_y = np.random.normal(0, 2, points.shape[1])
    
    return points + np.array([jitter_x, jitter_y])
```

**Touch Event Emulation (for Mobile API):**
When using mobile endpoints from desktop infrastructure, you must emulate:
- `touchstart`/`touchend` timestamps with realistic pressure duration (100-500ms)
- Multi-touch coordinates for pinch/zoom
- Accelerometer data (if using device orientation endpoints)

---

### **6. Titanium Implementation Architecture**

**Recommended Stack for Bulk Downloading:**

```
┌─────────────────────────────────────────────────────────────┐
│                    Orchestration Layer                      │
│              (Python + Celery + Redis Queue)                │
└─────────────────────────────────────────────────────────────┘
                              │
        ┌─────────────────────┼─────────────────────┐
        ▼                     ▼                     ▼
┌──────────────┐    ┌────────────────┐    ┌──────────────┐
│  Device Pool │    │  Signature     │    │   Browser    │
│   Manager    │    │    Service     │    │   Emulation  │
│              │    │                │    │   (Fallback) │
│ - Aged DIDs  │    │ - Node.js SDK  │    │              │
│ - Proxy bind │    │ - App-RPC      │    │ - Playwright │
│ - Warmup     │    │ - Cache layer  │    │ - Stealth    │
└──────────────┘    └────────────────┘    └──────────────┘
        │                     │                     │
        └─────────────────────┼─────────────────────┘
                              ▼
               ┌────────────────────────┐
               │    Request Router      │
               │  - Mobile API first    │
               │  - Web API fallback    │
               │  - Browser last resort │
               └────────────────────────┘
```

**Key Configuration:**
- **TLS/JA3**: Use `utls` (Go) or `curl-impersonate` to match Chrome 120+ fingerprints 
- **HTTP/2**: Ensure proper stream multiplexing and priority flags
- **Headers**: Rotate `sec-ch-ua`, `Accept-Language` based on IP geolocation
- **Timing**: Randomize request intervals (Poisson distribution, λ=2-5s)

---

### **7. Detection Evasion Checklist**

| Layer | Technique | Tool/Method |
|-------|-----------|-------------|
| **Network** | Residential/mobile proxies | Bright Data, Oxylabs, IPRoyal |
| **TLS** | JA3 fingerprint spoofing | `utls`, `curl-impersonate`, Browserless |
| **Device** | Valid device_id/iid pairs | App-RPC or TikHub API |
| **Signature** | Real-time X-Argus/X-Ladon | tiktok-signature + SDK injection |
| **Behavior** | Mouse curves, scroll physics | Custom Bezier + Playwright |
| **Identity** | Canvas/WebGL randomization | `puppeteer-extra-plugin-stealth` |

**Final Warning**: TikTok's anti-bot systems use **ensemble detection** — no single factor triggers bans, but deviation across multiple vectors (TLS + behavior + device + timing) creates a "bot score" that leads to shadowbans or hard blocks. Maintain consistency across all layers