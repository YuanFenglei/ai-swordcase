"""Double-click entry. Auto-fallback to uv when system Python lacks pygame."""
from pathlib import Path
import shutil
import subprocess
import sys
import traceback


def _try_launch_with_uv() -> bool:
    uv_bin = shutil.which("uv")
    if not uv_bin:
        return False
    demo_dir = Path(__file__).resolve().parent
    main_py = str(demo_dir / "main.py")
    creationflags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    for extra in (["--offline"], []):
        cmd = [uv_bin, "run", *extra, "--with", "pygame==2.6.1", "python", main_py, *sys.argv[1:]]
        proc = subprocess.run(cmd, cwd=str(demo_dir), creationflags=creationflags)
        if proc.returncode == 0:
            return True
    return False


try:
    from main import main
    main()
except ModuleNotFoundError as exc:
    if exc.name == "pygame" and _try_launch_with_uv():
        raise SystemExit(0)
    import tkinter as tk
    from tkinter import messagebox
    root = tk.Tk()
    root.withdraw()
    messagebox.showerror(
        "游戏启动失败",
        "当前 Python 缺少 pygame，请先运行：python -m pip install -r requirements.txt\n\n"
        + traceback.format_exc(),
    )
    root.destroy()
except Exception:
    import tkinter as tk
    from tkinter import messagebox
    root = tk.Tk()
    root.withdraw()
    messagebox.showerror("游戏启动失败", "请先运行：python -m pip install -r requirements.txt\n\n" + traceback.format_exc())
    root.destroy()
