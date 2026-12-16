import sys
try:
    from lupa import lua51 as L
except ImportError:
    import lupa as L
rt = L.LuaRuntime(unpack_returned_tuples=True)
rt.execute("package.path = './?.lua;' .. package.path")
rt.execute(open(sys.argv[1]).read())
