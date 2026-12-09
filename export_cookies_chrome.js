(() => {
  const host = "." + location.hostname.replace(/^www\./, "");
  const expiry = Math.floor(Date.now() / 1000) + 86400 * 365;
  const lines = [
    "# Netscape HTTP Cookie File",
    "# Generated from browser console",
    ""
  ];

  const foundNames = new Set();
  document.cookie.split(";").map(s => s.trim()).filter(Boolean).forEach(pair => {
    const idx = pair.indexOf("=");
    const name = idx >= 0 ? pair.slice(0, idx).trim() : pair.trim();
    const val = idx >= 0 ? pair.slice(idx + 1).trim() : "";
    if (!name) return;
    foundNames.add(name);
    lines.push(`${host}\tTRUE\t/\tTRUE\t${expiry}\t${name}\t${val}`);
  });

  const requiredAuth = ["SID", "HSID", "SSID", "LOGIN_INFO", "__Secure-1PSID"];
  const missingAuth = requiredAuth.filter(k => !foundNames.has(k));
  if (missingAuth.length) {
    console.warn(
      `[cookies.txt] Exported ${foundNames.size} JS-visible cookies, but HttpOnly auth cookies are hidden from document.cookie: ${missingAuth.join(", ")}. ` +
      `Use DevTools Application -> Cookies or a browser extension (e.g. "Get cookies.txt LOCALLY") to include HttpOnly cookies.`
    );
  } else {
    console.log(`[cookies.txt] Exported ${foundNames.size} cookies including auth tokens.`);
  }

  const blob = new Blob([lines.join("\n") + "\n"], { type: "text/plain" });
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob);
  a.download = "cookies.txt";
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
})();
