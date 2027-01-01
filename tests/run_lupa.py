"""Runs tests/run.lua with the Lua 5.1 bundled in lupa, for machines without Lua."""
import sys

try:
    from lupa import lua51
except ImportError:
    sys.exit("The lupa package is missing. Run: pip install lupa")

lua = lua51.LuaRuntime(unpack_returned_tuples=True)
lua.execute("arg = { ... }", *sys.argv[1:])
lua.execute('dofile("tests/run.lua")')
