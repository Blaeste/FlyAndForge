"""Lance les tests Lua de Fly & Forge hors du jeu (pip install lupa), sous Lua 5.1 et LuaJIT 2.1.

Usage : python tests/run.py [dossier de l'addon]     (défaut : FlyAndForge à côté de tests)
"""
import importlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/")
BASE = (sys.argv[1] if len(sys.argv) > 1 else HERE + "/../FlyAndForge").replace("\\", "/").rstrip("/") + "/"
sys.stdout.reconfigure(encoding="utf-8")
bad = 0
for name in ("lua51", "luajit21"):
    for script in ("test_economy.lua", "test_advice.lua", "test_sheet.lua", "test_tutorial.lua"):
        print("==", script, name)
        lua = importlib.import_module("lupa." + name).LuaRuntime(encoding="utf-8")
        g = lua.globals()
        g.ADDON_BASE = BASE
        # test_economy.lua cherche Economy.lua à partir de arg[0] et finit par os.exit en cas d'échec
        path = BASE + "tests/" + script if script == "test_economy.lua" else HERE + "/" + script
        lua.execute("arg = { [0] = ... }", path)
        lua.execute("os.exit = function(c) error('os.exit ' .. tostring(c), 0) end")
        try:
            lua.execute("assert(loadfile(...))()", HERE + "/" + script)
        except Exception as e:
            bad += 1
            print("ECHEC :", e)
sys.exit(1 if bad else 0)
