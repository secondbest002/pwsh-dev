/**
 * IG-Extractor.js :: Robust Version
 * 
 * Instructions:
 * 1. Open Instagram -> 'Following' list.
 * 2. Press F12 -> Console.
 * 3. Type 'allow pasting' and press Enter (first time only).
 * 4. Paste THIS code and press Enter.
 */

(function () {
    console.log("%c 󰖟 Analyzing Following list...", 'color: #88c0d0;');

    // Robust selector: Look for all links in the modal that look like profile links
    // We filter out common paths like /p/, /reels/, etc.
    const links = Array.from(document.querySelectorAll('a[role="link"], a[href*="/"]'));
    const usernames = links
        .map(a => a.getAttribute('href'))
        .filter(href => href && href.startsWith('/') && href.split('/').filter(Boolean).length === 1)
        .map(href => href.replace(/\//g, '').replace(/['"]/g, ''))
        .filter(name => {
            const reserved = ['explore', 'reels', 'direct', 'stories', 'accounts', 'emails', 'developer'];
            return name && !reserved.includes(name) && !name.includes('?');
        });

    // Deduplicate
    const uniqueUsernames = [...new Set(usernames)];

    if (uniqueUsernames.length > 0) {
        const result = uniqueUsernames.join('\n');
        copy(result);
        console.log(`%c 󰄬 SUCCESS: ${uniqueUsernames.length} usernames copied!`, 'color: #a3be8c; font-weight: bold; font-size: 16px;');
        console.log("%c Now run in PowerShell: igh -Manual", 'color: #88c0d0; font-size: 14px;');
    } else {
        console.log("%c 󰅚 ERROR: No usernames found.", 'color: #bf616a; font-weight: bold;');
        console.log("Make sure you scroll down the list first so accounts are loaded.");
    }
})();
