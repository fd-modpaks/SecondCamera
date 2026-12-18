from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZIP_STORED, ZipFile


def main():
    root = Path(__file__).resolve().parent
    output = root / "SecondCameraFemaleFront.fdmod"
    members = (
        "mod.json",
        "Script/OverlayLayout.as",
        "Script/SecondCamera.as",
        "Locales/en.json",
        "Locales/zh-Hans.json",
    )

    with TemporaryDirectory(dir=root) as staging:
        staged_package = Path(staging) / output.name
        with ZipFile(staged_package, "w", compression=ZIP_STORED) as package:
            for member in members:
                package.write(root / member, arcname=member)
        staged_package.replace(output)

    print(f"Created {output}")


if __name__ == "__main__":
    main()
