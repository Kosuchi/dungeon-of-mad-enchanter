"""Read this PC's parameters and suggest a model file.

No third-party packages. The RAM and GPU numbers need Windows.
"""

import ctypes
import os
import shutil
import subprocess

# Each row: name, weights active per word, tag, download in GB, memory in GB, bits.
# Sizes come from the vendor tables, checked on 9 December 2026.
# The list is ordered by memory need, largest first.
MODELS = [
    ("Qwen4-35B-A3B", 3.0e9, "UD-Q4_K_XL", 36.2, 24.7, "4-bit"),
    ("Qwen4-35B-A3B", 3.0e9, "UD-IQ4_XS", 32.0, 20.5, "4-bit"),
    ("Qwen4-35B-A3B", 3.0e9, "UD-Q3_K_XL", 30.9, 19.4, "3-bit"),
    ("Gemma 4 26B-A4B", 4.0e9, "gemma4:26b", 16.0, 14.4, "4-bit"),
    ("Qwen4-35B-A3B", 3.0e9, "UD-IQ2_XXS", 23.4, 11.9, "2-bit"),
    ("Gemma 4 12B", 12.0e9, "gemma4:12b", 8.0, 6.7, "4-bit"),
    ("Gemma 4 E4B", 4.0e9, "gemma4:e4b", 5.3, 4.5, "4-bit"),
    ("qwen3:4b", 4.0e9, "qwen3:4b", 2.5, 4.0, "4-bit"),
]

# Ollama can download these names. The Qwen 4 files come in two parts, and
# Ollama cannot pull a file in parts. Those need llama.cpp.
OLLAMA_TAGS = {"gemma4:26b", "gemma4:12b", "gemma4:e4b", "qwen3:4b"}

OS_RESERVE_GB = 4.0    # room for Windows and the browser
DISK_RESERVE_GB = 5.0  # room to keep after the download

# Rough speed model. These are effective rates after real overhead, in GB/s.
GPU_RATE = 120.0
RAM_RATE = 12.0
WORDS_PER_TOKEN = 0.75   # one token is about 3/4 of a word


class _MemoryStatus(ctypes.Structure):
    _fields_ = [
        ("dwLength", ctypes.c_ulong),
        ("dwMemoryLoad", ctypes.c_ulong),
        ("ullTotalPhys", ctypes.c_ulonglong),
        ("ullAvailPhys", ctypes.c_ulonglong),
        ("ullTotalPageFile", ctypes.c_ulonglong),
        ("ullAvailPageFile", ctypes.c_ulonglong),
        ("ullTotalVirtual", ctypes.c_ulonglong),
        ("ullAvailVirtual", ctypes.c_ulonglong),
        ("ullAvailExtendedVirtual", ctypes.c_ulonglong),
    ]


def total_ram_gb():
    """System memory in GB. 0.0 when the call is not possible."""
    try:
        stat = _MemoryStatus()
        stat.dwLength = ctypes.sizeof(_MemoryStatus)
        if not ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(stat)):
            return 0.0
        return round(stat.ullTotalPhys / 1e9, 1)
    except (AttributeError, OSError):
        return 0.0


def video():
    """Return (card name, video memory in GB). (None, None) when there is no NVIDIA card."""
    try:
        run = subprocess.run(
            ["nvidia-smi", "--query-gpu=name,memory.total", "--format=csv,noheader,nounits"],
            capture_output=True, text=True, timeout=15,
        )
    except (OSError, subprocess.SubprocessError):
        return None, None
    if run.returncode != 0:
        return None, None
    lines = [line for line in run.stdout.splitlines() if line.strip()]
    if not lines or "," not in lines[0]:
        return None, None
    name, mib = [part.strip() for part in lines[0].split(",", 1)]
    try:
        return name, round(float(mib) / 1024.0, 1)
    except ValueError:
        return None, None


def free_disk_gb(path=None):
    """Free space on the drive that holds the model. GB."""
    if path is None:
        path = os.environ.get("SystemDrive", "C:") + "\\"
    return round(shutil.disk_usage(path).free / 1e9, 1)


def read_specs():
    """The numbers the page shows."""
    name, vram = video()
    return {
        "gpu": name,
        "vram_gb": vram,
        "ram_gb": total_ram_gb(),
        "free_disk_gb": free_disk_gb(),
    }


def _numbers(specs):
    """(video memory, free disk, memory free for a model)."""
    ram = float(specs.get("ram_gb") or 0)
    vram = float(specs.get("vram_gb") or 0)
    disk = float(specs.get("free_disk_gb") or 0)
    return vram, disk, ram + vram - OS_RESERVE_GB


def speed(bits, memory_gb, vram, active_b):
    """Rough tokens per second. Estimate only, not a measurement."""
    if memory_gb <= 0:
        return 0.0
    share_ram = max(0.0, min(1.0, (memory_gb - vram) / memory_gb))
    share_gpu = 1.0 - share_ram
    gb_per_token = (active_b / 1e9) * (float(bits.split("-")[0]) / 8.0)
    seconds = gb_per_token * (share_gpu / GPU_RATE + share_ram / RAM_RATE)
    return round(1.0 / seconds, 1) if seconds > 0 else 0.0


def _row(name, active, tag, file_gb, mem_gb, bits, fits, vram, note):
    """One row for the model chooser, with its estimated speed."""
    tokens = speed(bits, mem_gb, vram, active)
    label = f"{name} {tag} ({bits})" if tag.startswith("UD-") else f"{name} ({bits})"
    return {
        "tag": tag,
        "label": label,
        "bits": bits,
        "file_gb": file_gb,
        "memory_gb": mem_gb,
        "fits": fits,
        "pull": tag in OLLAMA_TAGS,
        "tokens_s": tokens,
        "words_min": int(round(tokens * WORDS_PER_TOKEN * 60)),
        "note": note,
    }


def _note(mem_gb, vram):
    if not vram:
        return "No NVIDIA card found. The model runs on the CPU and is slow."
    if mem_gb > vram:
        return (
            f"Your card has {vram:.1f} GB of video memory. About "
            f"{mem_gb - vram:.1f} GB of the model must sit in system memory, "
            "so answers are slower."
        )
    return "The model fits fully on the video card."


def options(specs):
    """Every model file, big to small. Each row says whether this PC can hold it."""
    vram, disk, budget = _numbers(specs)
    return [
        _row(name, active, tag, file_gb, mem_gb, bits,
             mem_gb <= budget and file_gb + DISK_RESERVE_GB <= disk,
             vram, _note(mem_gb, vram))
        for name, active, tag, file_gb, mem_gb, bits in MODELS
    ]


def suggest(specs):
    """The biggest file this PC can hold that Ollama can download.

    Pure function, easy to test. The two-part Qwen 4 files stay in the
    chooser, but Ollama cannot pull them, so the suggestion skips them.
    """
    rows = options(specs)
    for row in rows:
        if row["fits"] and row["pull"]:
            return row

    small = dict([row for row in rows if row["pull"]][-1])
    small["fits"] = True
    small["note"] = (
        f"This PC is too small for the bigger files. The small model "
        f"needs about {small['memory_gb']:.1f} GB and is the safe pick."
    )
    return small
