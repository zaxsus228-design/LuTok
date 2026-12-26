from pathlib import Path
import plistlib
import sys
import zipfile

def resources(path):
    with zipfile.ZipFile(path) as ipa:
        for entry in ipa.namelist():
            parts = entry.split("/")
            if len(parts) != 4 or parts[:2] != ["Payload", "TikTok.app"]:
                continue
            if not parts[2].endswith(".lproj") or parts[3] != "InfoPlist.strings":
                continue
            info = plistlib.loads(ipa.read(entry))
            info["CFBundleDisplayName"] = "LuTok"
            info["CFBundleName"] = "LuTok"
            target = Path("Resources") / parts[2] / parts[3]
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))

if __name__ == "__main__":
    resources(sys.argv[1])
