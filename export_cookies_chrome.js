(() => {
  const host = "." + location.hostname.replace(/^www\./, "");
  const expiry = Math.floor(Date.now() / 1000) + 86400 * 30;
  const lines = ["# Netscape HTTP Cookie File", ""];
  document.cookie.split(";").map(s => s.trim()).filter(Boolean).forEach(pair => {
    const idx = pair.indexOf("=");
    const name = idx >= 0 ? pair.slice(0, idx) : pair;
    const val = idx >= 0 ? pair.slice(idx + 1) : "";
    lines.push(`${host}\tTRUE\t/\tTRUE\t${expiry}\t${name}\t${val}`);
  });
  const blob = new Blob([lines.join("\n") + "\n"], { type: "text/plain" });
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob);
  a.download = "cookies.txt";
  a.click();
  URL.revokeObjectURL(a.href);
})();
