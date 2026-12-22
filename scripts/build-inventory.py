"""Build the Lambda artifact from the two reviewed sources and locked Linux wheels."""
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parents[1] / "aws-finops"
source = root / "files"
output = root / "builds"
output.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=output) as temp:
    package = Path(temp) / "package"
    subprocess.run([
        sys.executable, "-m", "pip", "install", "--disable-pip-version-check",
        "--require-hashes", "--only-binary=:all:", "--no-compile",
        "--platform", "manylinux2014_x86_64", "--python-version", "3.12",
        "--target", str(package), "-r", str(source / "requirements.txt"),
    ], check=True)
    for name in ("index.py", "send_mail.py"):
        shutil.copyfile(source / name, package / name)
    artifact = Path(temp) / "inventory.zip"
    with zipfile.ZipFile(artifact, "w") as archive:
        for path in sorted(package.rglob("*")):
            if path.is_file():
                info = zipfile.ZipInfo(path.relative_to(package).as_posix())
                info.external_attr = 0o100644 << 16
                archive.writestr(info, path.read_bytes(), compress_type=zipfile.ZIP_DEFLATED)
    artifact.replace(output / artifact.name)
