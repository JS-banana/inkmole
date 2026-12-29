"""Assemble the offline design reference. This file is not an app build step."""
from base64 import b64encode
from pathlib import Path

HERE = Path(__file__).resolve().parent
SAMPLE = HERE / "sample"
MARKS = HERE / "assets"
PAGE = HERE.parents[1] / ".build" / "Design" / "Inkmole.html"


def render():
    text = (SAMPLE / "layout.html").read_text(encoding="utf-8")
    for token, file in [
        ("__CSS__", SAMPLE / "screen.css"),
        ("__SCRIPT__", SAMPLE / "actions.js"),
        ("__CHAT__", MARKS / "chatgpt.svg"),
    ]:
        text = text.replace(token, file.read_text(encoding="utf-8"))
    for token, file in [
        ("__SEA__", SAMPLE / "bookshop.png"),
        ("__BRAND__", HERE.parent / "images/identity/mole/paper.png"),
        ("__CLAUDE__", MARKS / "claude.png"),
        ("__DEEP__", MARKS / "deepseek.png"),
    ]:
        text = text.replace(token, b64encode(file.read_bytes()).decode("ascii"))
    PAGE.parent.mkdir(parents=True, exist_ok=True)
    PAGE.write_text(text, encoding="utf-8")
    print(PAGE)


if __name__ == "__main__":
    render()
