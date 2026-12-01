"""Double-click entry. Report missing dependencies rather than silently closing."""
import traceback

try:
    from main import main
    main()
except Exception:
    import tkinter as tk
    from tkinter import messagebox
    root = tk.Tk()
    root.withdraw()
    messagebox.showerror("游戏启动失败", "请先运行：python -m pip install -r requirements.txt\n\n" + traceback.format_exc())
    root.destroy()
