"""Discover Axon updates, render pinned recipes and index successful CI builds."""
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import tomllib

INDEX = Path("packages.txt")
GITHUB = {
    "cjson": ("DaveGamble/cJSON", "v"),
    "htop": ("htop-dev/htop", ""),
    "tree": ("Old-Man-Programmer/tree", ""),
    "jq": ("jqlang/jq", "jq-"),
    "tmux": ("tmux/tmux", ""),
    "zstd": ("facebook/zstd", "v"),
    "fd": ("sharkdp/fd", "v"),
    "onefetch": ("o2sh/onefetch", ""),
    "fzf": ("junegunn/fzf", "v"),
    "ripgrep": ("BurntSushi/ripgrep", ""),
    "lsof": ("lsof-org/lsof", ""),
}
DIRECTORIES = {
    "which": "https://ftp.gnu.org/gnu/which/",
    "coreutils": "https://ftp.gnu.org/gnu/coreutils/",
    "rsync": "https://download.samba.org/pub/rsync/src/",
    "lua": "https://www.lua.org/ftp/",
    "nano": "https://www.nano-editor.org/dist/v9/",
    "strace": "https://strace.io/files/",
}
PACKAGES = [*GITHUB, *DIRECTORIES, "bash", "sqlite", "kria", "file", "tcc"]
VERSION = r"[0-9]+(?:\.[0-9]+){1,3}"


def download(url):
    return subprocess.check_output(["curl", "-fsSL", "--retry", "2", "--max-time", "90",
                                    "--proto", "=https", url])


def api(endpoint):
    return json.loads(subprocess.check_output(["gh", "api", "repos/" + endpoint]))


def upstream(version):
    return re.sub(r"\.axon[0-9]+$", "", version)


def key(version):
    match = re.fullmatch(f"({VERSION})([a-z]?)", upstream(version))
    if not match:
        raise ValueError(version)
    return tuple(map(int, match[1].split("."))), match[2]


def latest(name):
    if name in GITHUB:
        repo, prefix = GITHUB[name]
        if name in ("tree", "htop", "cjson"):
            tags = [tag["name"] for tag in api(repo + "/tags")]
        else:
            tags = [api(repo + "/releases/latest")["tag_name"]]
        pattern = prefix + VERSION + ("[a-z]?" if name == "tmux" else "")
        return max((t.removeprefix(prefix) for t in tags if re.fullmatch(pattern, t)), key=key)
    if name == "file":
        return max((t["name"][4:].replace("_", ".") for t in api("file/file/tags")
                    if re.fullmatch(r"FILE\d+_\d+", t["name"])), key=key)
    page = download(DIRECTORIES[name]).decode(errors="replace")
    pattern = rf'{name}-({VERSION})\.tar\.(?:gz|xz)'
    if name == "lua":
        pattern = r'lua-(5\.4\.\d+)\.tar\.gz'
    if name == "strace":
        pattern = rf'({VERSION})/'
    return max(re.findall('href="' + pattern + '"', page, re.I), key=key)


def recipe(name):
    return Path("recipes") / (name + ".sh")


def field(text, label):
    return re.search(rf'^{label}="([^"]+)"', text, re.M)[1]


def filename(name, version):
    return f"{name}-{version}-x86_64.tar.gz"


def replace_version(text, item):
    name, old, new = item["name"], item["old"], item["version"]
    if name == "bash":
        count = old.split(".")[-1]
        level = new.split(".")[-1]
        return (text.replace("\n)\nsource_dir", "".join("\n    " + h for h in item["patches"])
                             + "\n)\nsource_dir")
                .replace(f"seq 1 {count}", f"seq 1 {level}")
                .replace(f"PATCHLEVEL {count}$", f"PATCHLEVEL {level}$")
                .replace(filename(name, old), filename(name, new)))
    if name == "tcc":
        text = text.replace(field(text, "source_commit"), item["commit"])
    if name == "sqlite":
        text = re.sub(r"\d{4}/sqlite-src-", item["year"] + "/sqlite-src-", text)
        text = re.sub(r"sqlite-src-\d+", "sqlite-src-" + item["code"], text)
        return text.replace(filename(name, old), filename(name, new))
    if name == "kria":
        text = text.replace(field(text, "source_url").split("/")[-1][:40], item["commit"])
    if old != upstream(old):
        text = text.replace(old, upstream(old))
        old = upstream(old)
    return text.replace(old, new)


def discover(name, old):
    text = recipe(name).read_text()
    item = dict(name=name, old=old)
    # New recipes may already pin a release newer than the published archive.
    if filename(name, old) not in text:
        if 'output="' in text:
            archive = Path(field(text, "output")).name
            pinned = archive.removeprefix(name + "-").removesuffix("-x86_64.tar.gz")
        else:
            pinned = field(text, "version")
        revision = int(old.split(".axon")[-1]) if old != upstream(old) else 0
        if key(pinned) > key(old) or pinned == f"{upstream(old)}.axon{revision+1}":
            return dict(item, version=pinned, pinned=True)
        if old != pinned:
            raise ValueError("unexpected recipe version")
    if name == "tcc":
        with tempfile.TemporaryDirectory() as tmp:
            subprocess.run(["git", "clone", "-q", "https://repo.or.cz/tinycc.git", tmp], check=True)
            def git(*args):
                return subprocess.check_output(["git", "-C", tmp, *args]).decode().strip()
            commit = git("rev-parse", "HEAD")
            previous = field(text, "source_commit")
            if previous == commit:
                return
            git("merge-base", "--is-ancestor", previous, commit)
            base = Path(tmp, "VERSION").read_text().strip()
            if base != "0.9.28rc":
                raise ValueError("review TCC version patch for new release")
            return dict(item, version=base + ".git" + git("rev-list", "--count", "HEAD"), commit=commit)
    if name == "bash":
        root = "https://ftp.gnu.org/gnu/bash/bash-5.3-patches/"
        level = max(map(int, re.findall(rb'href="bash53-(\d{3})"', download(root))))
        start = int(old.split(".")[-1]) + 1
        if level < start:
            return
        hashes = [hashlib.sha256(download(root + f"bash53-{i:03}")).hexdigest()
                  for i in range(start, level + 1)]
        return dict(item, version=f"5.3.{level}", patches=hashes)
    if name == "sqlite":
        page = download("https://www.sqlite.org/download.html").decode()
        new, item["year"], item["code"], digest = re.search(
            rf"PRODUCT,({VERSION}),(\d{{4}})/sqlite-src-(\d+)\.zip,\d+,([a-f0-9]{{64}})", page).groups()
    elif name == "kria":
        commit = api("Kria-Labs/kria-lang/commits/HEAD")["sha"]
        item["commit"] = commit
        cargo = download(f"https://raw.githubusercontent.com/Kria-Labs/kria-lang/{commit}/Cargo.toml")
        new = tomllib.loads(cargo.decode())["package"]["version"]
    else:
        new = latest(name)
    if key(new) <= key(old):
        return
    item["version"] = new
    label = "tmux" if name == "tmux" else "source"
    url = field(replace_version(text, item), label + "_url")
    data = download(url)
    if name == "sqlite" and hashlib.sha3_256(data).hexdigest() != digest:
        raise ValueError("SQLite checksum mismatch")
    return dict(item, sha256=hashlib.sha256(data).hexdigest())


def render(item):
    name = item["name"]
    path = recipe(name)
    if item.get("pinned"):
        return
    text = replace_version(path.read_text(), item)
    if "sha256" in item:
        label = "tmux" if name == "tmux" else "source"
        text = text.replace(field(text, label + "_sha256"), item["sha256"])
    path.write_text(text)


def plan():
    versions = {row.split("|")[0]: row.split("|")[1] for row in INDEX.read_text().splitlines()}
    updates, failures = [], []
    with concurrent.futures.ThreadPoolExecutor(5) as pool:
        tasks = {n: pool.submit(discover, n, versions[n]) for n in PACKAGES}
        for name, task in tasks.items():
            try:
                item = task.result()
                if item:
                    updates.append(item)
                print(name, versions[name], "->", item["version"] if item else "current")
            except Exception as error:
                failures.append(name)
                print(f"::error::{name} discovery failed: {error}")
    if "GITHUB_OUTPUT" in os.environ:
        with open(os.environ["GITHUB_OUTPUT"], "a") as out:
            print("updates=" + json.dumps(updates, separators=(",", ":")), file=out)
            print("failed=" + ",".join(failures), file=out)
    elif failures:
        sys.exit(1)


def validate(path):
    with tarfile.open(path, "r:gz") as archive:
        payload = False
        for entry in archive:
            if entry.name.split("/")[0] != "usr" or ".." in entry.name.split("/"):
                raise ValueError(entry.name)
            tarfile.data_filter(entry, "/axon-root")
            if entry.isfile() and entry.size:
                payload = True
        if not payload:
            raise ValueError("empty package")


def publish(items):
    lines = INDEX.read_text().splitlines()
    for item in items:
        name, old, new = item["name"], item["old"], item["version"]
        file = filename(name, new)
        source = Path("incoming", file)
        if not source.is_file():
            if os.environ.get("BUILD_RESULT") == "success":
                raise FileNotFoundError(source)
            print(f"Skipping {name}, no successful build")
            continue
        validate(source)
        i, = [i for i, line in enumerate(lines) if line.startswith(name + "|")]
        fields = lines[i].split("|")
        previous = filename(name, old)
        if fields[1] != old or not fields[3].endswith("/" + previous):
            raise ValueError("stale package index")
        fields += [""] * (7 - len(fields))
        fields[1:4] = [new, str(source.stat().st_size), fields[3].removesuffix(previous) + file]
        fields[6] = hashlib.sha256(source.read_bytes()).hexdigest()
        lines[i] = "|".join(fields)
        render(item)
        shutil.copyfile(source, Path("pkgs", file))
        Path("pkgs", previous).unlink()
        print(f"Published {name} {new}")
    INDEX.write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    if sys.argv[1] == "plan":
        plan()
    elif sys.argv[1] == "prepare":
        render(json.loads(os.environ["ITEM"]))
    elif sys.argv[1] == "validate":
        validate(Path(sys.argv[2]))
    elif sys.argv[1] == "publish":
        publish(json.loads(os.environ["UPDATES"]))
