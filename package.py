from pathlib import Path
import plistlib
import shutil
import subprocess
import zipfile

app = Path("build/Payload/TikTok.app")
with zipfile.ZipFile("build/TikTok.ipa") as archive:
    for member in archive.infolist():
        if not member.filename.startswith("Payload/TikTok.app/"):
            continue
        if member.filename.startswith(("Payload/TikTok.app/PlugIns/", "Payload/TikTok.app/_CodeSignature/")):
            continue
        if member.filename == "Payload/TikTok.app/embedded.mobileprovision":
            continue
        if ".." in Path(member.filename).parts:
            raise ValueError(member.filename)
        path = Path(archive.extract(member, "build"))
        if member.external_attr >> 16 & 0o111:
            path.chmod(0o755)
info_path = app / "Info.plist"
info = plistlib.loads(info_path.read_bytes())
info.update(plistlib.loads(Path("Resources/Info.plist").read_bytes()))
info.update(CFBundleIdentifier="org.lutok.ios.native", CFBundleName="LuTok", MinimumOSVersion="26.0")
info_path.write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
for source in Path("Resources").rglob("*"):
    if source.is_file() and source.name != "Info.plist":
        destination = app / source.relative_to("Resources")
        destination.parent.mkdir(exist_ok=True, parents=True)
        shutil.copyfile(source, destination)
shutil.copyfile("build/LuTok.dylib", app / "Frameworks/LuTok.dylib")
exe = app / info["CFBundleExecutable"]
exe.chmod(0o755)
subprocess.run(["build/insert_dylib", "--inplace", "--weak", "--no-strip-codesig",
                "@rpath/LuTok.dylib", str(exe)], check=True)
subprocess.run(["zip", "-qyr", "../packages/LuTok.ipa", "Payload"], cwd="build", check=True)
