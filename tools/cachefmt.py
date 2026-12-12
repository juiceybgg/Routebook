import struct, sys
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
import read_only_cache_inspector as R

def parse(data):
    count = struct.unpack_from('<I', data, 0x14)[0]
    c = R.Cursor(data, 24, 'Modules')
    mods = []
    for _ in range(count):
        start = c.pos
        key, koff, _ = c.fstring('key')
        m = R.read_module(c, key, koff)
        mods.append({'key': key, 'start': start, 'end': c.pos, 'm': m})
    tail = c.pos
    tables = [R.read_tail_table(c, i) for i in range(7)]
    assert c.pos == len(data)
    return {'mods': mods, 'tail': tail, 'tables': tables}
