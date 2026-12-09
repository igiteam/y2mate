cat << 'EOF' > chrome_cookies.sh
#!/bin/bash
set -e

OUT_DIR="$(pwd)"
OUT_FILE="$OUT_DIR/cookies.txt"
CHROME_BASE="$HOME/Library/Application Support/Google/Chrome"

COOKIE_DB=""
for prof in "Default" "Profile 1" "Profile 2" "Profile 3"; do
    if [ -f "$CHROME_BASE/$prof/Cookies" ]; then
        COOKIE_DB="$CHROME_BASE/$prof/Cookies"
        break
    fi
done

if [ -z "$COOKIE_DB" ]; then
    echo "Could not find Chrome Cookies database under $CHROME_BASE" >&2
    exit 1
fi

TMP_DB="/tmp/chrome_cookies_copy_$$.db"
trap 'rm -f "$TMP_DB"' EXIT
cp "$COOKIE_DB" "$TMP_DB"

SAFE_STORAGE_PW="$(security find-generic-password -w -s "Chrome Safe Storage" -a "Chrome" 2>/dev/null || true)"
if [ -z "$SAFE_STORAGE_PW" ]; then
    echo "Could not read 'Chrome Safe Storage' from macOS Keychain. Make sure you click Allow if prompted." >&2
    exit 1
fi

python3 - "$TMP_DB" "$SAFE_STORAGE_PW" "$OUT_FILE" << 'PYEOF'
import hashlib
import sqlite3
import subprocess
import sys
import tempfile
import os

db_path, password, out_file = sys.argv[1], sys.argv[2], sys.argv[3]

# Chrome macOS v10 key: PBKDF2-HMAC-SHA1(password, b"saltysalt", 1003, 16)
key = hashlib.pbkdf2_hmac("sha1", password.encode("utf-8"), b"saltysalt", 1003, dklen=16)
key_hex = key.hex()

def decrypt_v10(enc_val: bytes) -> str:
    if not enc_val:
        return ""
    if not enc_val.startswith(b"v10"):
        try:
            return enc_val.decode("utf-8", errors="ignore")
        except Exception:
            return ""
    ct = enc_val[3:]
    if not ct:
        return ""
    iv_hex = ("20" * 16)  # 16 space bytes (0x20) used by Chromium on macOS
    with tempfile.NamedTemporaryFile(delete=False) as fin, tempfile.NamedTemporaryFile(delete=False) as fout:
        fin.write(ct)
        fin_path, fout_path = fin.name, fout.name
    try:
        res = subprocess.run(
            ["openssl", "enc", "-aes-128-cbc", "-d", "-K", key_hex, "-iv", iv_hex, "-in", fin_path, "-out", fout_path],
            capture_output=True,
        )
        if res.returncode != 0:
            return ""
        raw_dec = open(fout_path, "rb").read()
        # Chromium prepends 32-byte SHA256 domain hash to v10 decrypted payloads
        if len(raw_dec) > 32:
            return raw_dec[32:].decode("utf-8", errors="ignore")
        return raw_dec.decode("utf-8", errors="ignore")
    finally:
        for p in (fin_path, fout_path):
            if os.path.exists(p):
                os.remove(p)

conn = sqlite3.connect(db_path)
cur = conn.cursor()
rows = cur.execute(
    "SELECT host_key, path, is_secure, expires_utc, name, value, encrypted_value FROM cookies "
    "WHERE host_key LIKE '%youtube.com%' OR host_key LIKE '%google.com%'"
).fetchall()
conn.close()

written = 0
with open(out_file, "w", encoding="utf-8") as out:
    out.write("# Netscape HTTP Cookie File\n# Generated from Google Chrome\n\n")
    for host_key, path, is_secure, expires_utc, name, value, enc_val in rows:
        val = value or decrypt_v10(enc_val or b"")
        if not name:
            continue
        domain = host_key if host_key.startswith(".") else ("." + host_key)
        flag = "TRUE" if domain.startswith(".") else "FALSE"
        secure = "TRUE" if is_secure else "FALSE"
        # Chromium expires_utc is microseconds since 1601-01-01; convert to Unix epoch seconds
        expiry = max(0, int((expires_utc or 0) / 1_000_000) - 11644473600) if expires_utc else 0
        out.write(f"{domain}\t{flag}\t{path or '/'}\t{secure}\t{expiry}\t{name}\t{val}\n")
        written += 1

print(f"Saved {written} YouTube/Google cookies to: {out_file}")
PYEOF
EOF
chmod +x chrome_cookies.sh && ./chrome_cookies.sh
