from pathlib import Path
import hashlib, plistlib, zipfile, sys, struct

SOURCE_SHA256 = "ac6fb501ab37cc75424977024984afef0702e7f03c4f26273242a6fbe8ba6a3d"

def check(path, output):
    if not output:
        digest = hashlib.sha256()
        with path.open("rb") as source:
            for chunk in iter(lambda: source.read(1024 * 1024), b""):
                digest.update(chunk)
        if digest.hexdigest() != SOURCE_SHA256:
            raise SystemExit("Ожидается исходная сборка TikTok 44.2.0 из AppTesters.")
    with zipfile.ZipFile(path) as archive:
        root = "Payload/TikTok.app/"
        info = plistlib.loads(archive.read(root + "Info.plist"))
        if info.get("CFBundleVersion") != "442036":
            raise SystemExit("Неверная версия TikTok.")
        if output:
            if info.get("CFBundleDisplayName") != "LuTok" or info.get("CFBundleIdentifier") == "com.zhiliaoapp.musically":
                raise SystemExit("Проверьте имя и идентификатор LuTok.")
            if "LuTokIcon" not in info["CFBundleIcons"]["CFBundlePrimaryIcon"]["CFBundleIconFiles"]:
                raise SystemExit("Отсутствует ссылка на иконку LuTok.")
            for suffix in ["Frameworks/LuTok.dylib", "LuTokIcon@2x.png", "LuTokIcon@3x.png"]:
                archive.getinfo(root + suffix)
        elif info.get("CFBundleIdentifier") != "com.zhiliaoapp.musically":
            raise SystemExit("Неверный идентификатор TikTok.")
        data = archive.read(root + info["CFBundleExecutable"])
        if data[:4] != b"\xcf\xfa\xed\xfe":
            raise SystemExit("Ожидается 64-битный Mach-O.")
        offset = 32
        libraries = []
        for _ in range(struct.unpack_from("<I", data, 16)[0]):
            command, size = struct.unpack_from("<II", data, offset)
            if command in (0xc, 0x80000018):
                start = offset + struct.unpack_from("<I", data, offset + 8)[0]
                libraries.append(data[start:offset+size].split(b"\0")[0])
            offset += size
        if output and b"@rpath/LuTok.dylib" not in libraries:
            raise SystemExit("Приложение не загружает LuTok.dylib.")
        if b"@rpath/MusicallyCore.framework/MusicallyCore" not in libraries:
            raise SystemExit("Не найден нативный клиент TikTok.")
        if archive.testzip() is not None:
            raise SystemExit("Повреждённый архив.")
        print(info["CFBundleIdentifier"], info["CFBundleShortVersionString"], "OK")

if __name__ == "__main__":
    check(Path(sys.argv[1]), "--output" in sys.argv)
