from pathlib import Path
import plistlib
import re
from zipfile import ZipFile

required = {
    "UIInterfaceOrientationPortrait",
    "UIInterfaceOrientationPortraitUpsideDown",
    "UIInterfaceOrientationLandscapeLeft",
    "UIInterfaceOrientationLandscapeRight",
}
archives = list(Path("build/ios/ipa").glob("*.ipa"))
if not archives:
    raise SystemExit("No IPA found")
for archive in archives:
    with ZipFile(archive) as ipa:
        [path] = [p for p in ipa.namelist() if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", p)]
        info = plistlib.loads(ipa.read(path))
    for key in ("UISupportedInterfaceOrientations", "UISupportedInterfaceOrientations~ipad"):
        values = info.get(key)
        if not isinstance(values, list) or not required.issubset(values):
            raise SystemExit(f"{archive}: invalid {key}: {values}")
    print(f"{archive}: orientation check passed")
