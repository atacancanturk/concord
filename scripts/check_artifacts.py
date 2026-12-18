"""Reject generated or private artifacts even when force-added to Git."""
import subprocess
import sys
from pathlib import PurePosixPath


def blocked(name):
    path = PurePosixPath(name.lower())
    return (
        bool(set(path.parts) & {
            "models", ".build", "target", "private", "node_modules",
            "playwright-report", "test-results",
        })
        or path.parts[:2] == ("data", "local")
        or (path.name.startswith(".env.") and path.name != ".env.example")
        or path.name == ".env"
        or path.suffix in {
            ".gguf", ".safetensors", ".onnx", ".pt", ".pth", ".ckpt", ".bin",
            ".jar", ".zip", ".dump", ".log", ".key", ".pem", ".pfx", ".p12", ".har",
        }
    )


if __name__ == "__main__":
    files = subprocess.check_output(["git", "ls-files", "-z"]).decode().split("\0")
    rejected = [name for name in files if name and blocked(name)]
    if rejected:
        sys.exit("Remove restricted artifacts from the index: " + repr(rejected))
