#!/bin/bash

# Google Chrome Cookie Extractor with Auto-Open Finder & YouTube Filter
set -e

echo "=== Google Chrome Cookie Extractor ==="

# 1. Ensure yt-dlp is installed (handles macOS Chrome Keychain decryption natively)
if ! command -v yt-dlp >/dev/null 2>&1; then
    echo "Installing yt-dlp..."
    if command -v brew >/dev/null 2>&1; then
        brew install yt-dlp
    else
        pip3 install -U yt-dlp
    fi
fi

# 2. Locate Chrome Cookies SQLite database on macOS
CHROME_BASE="$HOME/Library/Application Support/Google/Chrome"
COOKIE_PATHS=(
    "$CHROME_BASE/Default/Cookies"
    "$CHROME_BASE/Profile 1/Cookies"
    "$CHROME_BASE/Profile 2/Cookies"
)

FOUND_PATH=""
for path in "${COOKIE_PATHS[@]}"; do
    if [ -f "$path" ]; then
        FOUND_PATH="$path"
        break
    fi
done

if [ -z "$FOUND_PATH" ]; then
    echo "❌ No Google Chrome cookie file found under: $CHROME_BASE"
    exit 1
fi

PROFILE_DIR=$(dirname "$FOUND_PATH")
PROFILE_NAME=$(basename "$PROFILE_DIR")
COOKIE_FILENAME="Chrome_${PROFILE_NAME// /_}_Cookies"
CURRENT_DIR=$(pwd)

echo "📍 Chrome profile: $PROFILE_NAME"
echo "📍 Cookie DB location: $FOUND_PATH"
echo "📁 Current directory: $CURRENT_DIR"
echo ""

# 3. Offer to open Finder to the Chrome profile folder
read -p "Do you want to open Finder to the Chrome cookie location? (Y/n) " open_finder
case $open_finder in
    [Yy]* | "" )
        echo "Opening Finder..."
        open "$PROFILE_DIR"
        ;;
esac

echo ""
echo "📋 Optional backup step (or press Y directly to extract from Chrome):"
echo "1. Copy 'Cookies' from the Finder window if you want a local copy"
echo "2. Paste it in this folder as '$COOKIE_FILENAME' (or skip — yt-dlp reads Chrome directly)"
echo ""

while true; do
    read -p "Ready to extract Chrome cookies now? (Y/n) " answer
    case $answer in
        [Yy]* | "" )
            echo "✅ Extracting cookies from Google Chrome ($PROFILE_NAME)..."
            break
            ;;
        [Nn]* )
            echo "Please get ready and then press Y."
            ;;
        * )
            echo "Please answer Y or N."
            ;;
    esac
done

# 4. Extract cookies from Chrome (macOS will ask for Keychain access to 'Chrome Safe Storage' — click Allow)
yt-dlp \
    --cookies-from-browser "chrome:$PROFILE_NAME" \
    --cookies cookies_all.txt \
    --skip-download \
    "https://www.youtube.com/" >/dev/null 2>&1 || true

if [ -s "cookies_all.txt" ]; then
    echo "✅ Success! Extracted Chrome cookies."
    echo "🔍 Filtering for YouTube & Google auth cookies only..."

    # Keep Netscape header + youtube.com + google.com (needed for YouTube login sessions)
    grep -E "(youtube\.com|google\.com|^#)" cookies_all.txt > cookies.txt

    TOTAL_COOKIES=$(grep -c -v "^#" cookies_all.txt 2>/dev/null || echo "0")
    YOUTUBE_COOKIES=$(grep -c -v "^#" cookies.txt 2>/dev/null || echo "0")

    rm -f cookies_all.txt

    echo "📊 Kept $YOUTUBE_COOKIES YouTube/Google cookies (from $TOTAL_COOKIES total cookies)"

    # Clean up if user pasted a manual copy
    if [ -f "$COOKIE_FILENAME" ] || [ -f "Cookies" ]; then
        read -p "Remove copied local 'Cookies' database file? (Y/n) " cleanup
        case $cleanup in
            [Yy]* | "" ) rm -f "$COOKIE_FILENAME" "Cookies" ;;
        esac
    fi

    echo "🎉 Done! Use: yt-dlp --cookies cookies.txt [URL]"
else
    rm -f cookies_all.txt
    echo "❌ Extraction failed. Make sure you clicked 'Allow' on the macOS Keychain prompt for 'Chrome Safe Storage'."
    exit 1
fi
