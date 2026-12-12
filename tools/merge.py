"""Merge a game-generated single-mod PrecompiledScript.Cache into a stock cache.

Stock modules are copied byte-for-byte. The mod module is appended. Script-created function/type IDs in the
mod that collide with different meanings in the stock tables are renumbered; static-name indices are shifted;
the seven reference tables are rebuilt as stock rows + mod rows.
"""
import os, struct, sys, hashlib
sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
import read_only_cache_inspector as R
from cachefmt import parse

ID_OPS_FUNC = {'CALL', 'CALLINTF', 'CALLBND', 'ALLOC', 'FuncPtr'}
ID_OPS_TYPE = {'ADDSi', 'ALLOC', 'TYPEID', 'LoadThisR', 'LoadRObjR', 'LoadVObjR', 'REFCPY', 'Cast', 'ClrVPtr', 'ChkNullS'}
M64 = (1 << 64) - 1
TYPEID_FLAGS = 0x40000000 | 0x20000000

def u32(v): return struct.pack('<I', v & 0xFFFFFFFF)
def rows_raw(data, t):
    rows = t['rows']; out = []
    for i, r in enumerate(rows):
        end = r.get('end') or (rows[i + 1]['offset'] if i + 1 < len(rows) else t['entries_end'])
        out.append(bytearray(data[r['offset']:end]))
    return out

def _dtype(data, off):
    flags = tuple(struct.unpack_from('<6i', data, off))
    type_info, token = struct.unpack_from('<qi', data, off + 24)
    return flags, type_info, token

def describers(data, p):
    """Describe types/functions by name, module, namespace and full signature (pointers resolved to names)."""
    trows = {r['key']: r['value'] for r in p['tables'][0]['rows']}
    frows = {r['key']: r['value'] for r in p['tables'][2]['rows']}
    memo = {}
    def tdesc(ptr, depth=0):
        if ptr == 0:
            return None
        if ptr in memo:
            return memo[ptr]
        v = trows.get(ptr)
        if v is None or depth > 8:
            return ('?',)
        memo[ptr] = (v['name'], v['module'], v['namespace'])   # cycle guard
        subs = tuple(ddesc(v['subtypes_offset'] + 36 * i, depth + 1) for i in range(v['subtype_count']))
        memo[ptr] = (v['name'], v['module'], v['namespace'], subs)
        return memo[ptr]
    def ddesc(off, depth=0):
        flags, ti, token = _dtype(data, off)
        return (flags, token, tdesc(ti, depth + 1))
    def fdesc(ptr):
        v = frows.get(ptr)
        if v is None:
            return None
        c = R.Cursor(data, v['offset'], 'f')
        for _ in range(3):
            c.sia('f')
        for _ in range(3):
            c.bool4('f')
        c.i64('f')
        n, start, _ = c.fixed_array(36, 'f')
        params = tuple(ddesc(start + 36 * i) for i in range(n))
        ret = ddesc(c.pos)
        return (v['name'], v['module'], v['namespace'], v['is_const'], v['is_method'],
                tdesc(v['object_type']), params, ret)
    return tdesc, fdesc

def meaning(p, data, idt):
    tdesc, fdesc = describers(data, p)
    ptr = {r['key']: r['value'] for r in p['tables'][idt]['rows']}
    return {k: (tdesc(v) if idt == 1 else fdesc(v)) for k, v in ptr.items()}

def merge(stock, gen):
    ps, pg = parse(stock), parse(gen)
    stock_names = {m['key'] for m in ps['mods']}
    # Modules that already exist in the stock cache are compile-time stand-ins: drop them.
    stubs = [m['key'] for m in pg['mods'] if m['key'] in stock_names]
    keep_mods = [m for m in pg['mods'] if m['key'] not in stock_names]
    assert keep_mods, 'generated cache has no new modules'

    # 1. IDs. A generated id whose meaning (name/module/signature) exists in the stock cache is mapped
    # to the stock id (stand-in members, shared engine template instances); an id that clashes with a
    # different stock meaning gets a fresh id; anything else is kept.
    remap = {}
    use_stock = set()
    for idt, reft in ((1, 0), (3, 2)):
        ms, mg = meaning(ps, stock, idt), meaning(pg, gen, idt)
        rev = {}
        for k, v in ms.items():
            rev.setdefault(v, []).append(k)
        used = set(ms) | set(mg)
        if idt == 3:
            nxt = max(used) + 1000
        else:
            low = max(k & 0xFFFFF for k in used) + 0x100
        for k in sorted(mg):
            v = mg[k]
            if k in ms and ms[k] == v:
                use_stock.add((idt, k))          # same id, same meaning: the stock row serves
            elif v is not None and len(rev.get(v, [])) == 1:
                target = rev[v][0]
                use_stock.add((idt, k))
                if target != k:
                    remap[k] = target
            elif k in ms and ms[k] != v:
                if idt == 3:
                    new = nxt; nxt += 1
                else:
                    new = (k & ~0xFFFFF) | low; low += 1
                assert new not in used
                remap[k] = new; used.add(new)
    shared_same = use_stock

    # Property offsets on stand-in classes: map each generated (type, offset) to the real offset by name.
    def props_by_type(p):
        d = {}
        for r in p['tables'][6]['rows']:
            k = r['key'] & M64
            d.setdefault(R.as_i32((k >> 1) & 0xFFFFFFFF), {})[k >> 33] = r['value']['name']
        return d
    sprops, gprops = props_by_type(ps), props_by_type(pg)
    stub_mod_names = {m['m']['name'] for m in pg['mods'] if m['key'] in stock_names}
    gtypes = meaning(pg, gen, 1)
    offset_fix = {}
    for gtid, offs in gprops.items():
        mt = gtypes.get(gtid)
        if mt is None or len(mt) < 2 or mt[1] not in stub_mod_names:
            continue
        stid = remap.get(gtid, gtid)
        real = {name: off for off, name in sprops.get(stid, {}).items()}
        for off, name in offs.items():
            assert name in real, f'stand-in property {mt[0]}.{name} not found in the stock class'
            offset_fix[(gtid, off)] = real[name]

    # 2. Patch the mod module bytes
    shift = ps['tables'][5]['count']
    maps_g = R.build_reference_maps(pg['tables'])
    patched = []
    mod_blobs = []
    for mod in keep_mods:
        mb = bytearray(gen[mod['start']:mod['end']])
        base = mod['start']
        bc_ranges = []
        for f in mod['m']['functions']:
            bc_ranges.append((f['bytecode_offset'], f['bytecode_end']))
            for ins in R.disassemble_bc(f['bytecode_values']):
                op = ins['name']
                if op in ('ADDSi', 'LoadThisR', 'LoadRObjR', 'LoadVObjR') and ins['dwords'] and ins['words']:
                    gtid = R.as_i32(ins['dwords'][0][0])
                    wi = 1 if op in ('LoadRObjR', 'LoadVObjR') else 0
                    if len(ins['words']) > wi:
                        wval, widx = ins['words'][wi]
                        if (gtid, wval) in offset_fix:
                            off = f['bytecode_offset'] + widx * 4 + (2 if widx == ins['offset_dw'] else 0)
                            assert struct.unpack_from('<H', gen, off)[0] == wval
                            newo = offset_fix[(gtid, wval)]
                            mb[off - base:off - base + 2] = struct.pack('<H', newo)
                            patched.append((f['name'], op + ' offset', wval, newo))
                        elif gtid in {t for t, _ in offset_fix}:
                            raise AssertionError(f'unmapped stand-in member offset {wval} in {f["name"]}')
                for value, idx in ins.get('dwords', []):
                    v = R.as_i32(value)
                    op = ins['name']
                    # Type ids may carry AngelScript handle flags (asTYPEID_OBJHANDLE / HANDLETOCONST).
                    flags = (value & 0xFFFFFFFF) & TYPEID_FLAGS if op == 'TYPEID' else 0
                    core = R.as_i32((value & 0xFFFFFFFF) & ~TYPEID_FLAGS) if op == 'TYPEID' else v
                    if core in remap:
                        assert op in ID_OPS_FUNC | ID_OPS_TYPE, f'id {v} in unexpected op {op} ({f["name"]})'
                        off = f['bytecode_offset'] + idx * 4
                        assert struct.unpack_from('<i', gen, off)[0] == v
                        newv = (remap[core] & 0xFFFFFFFF) | flags
                        mb[off - base:off - base + 4] = u32(newv); patched.append((f['name'], op, v, R.as_i32(newv)))
            for ref in R.resolve_function_references(f, maps_g):
                if ref['kind'] == 'static_name':
                    off = ref['argument_byte_offset']
                    cur = struct.unpack_from('<i', gen, off)[0]
                    assert cur == ref['id'], (f['name'], hex(off), cur, ref['id'])
                    mb[off - base:off - base + 4] = u32(cur + shift); patched.append((f['name'], 'static', cur, cur + shift))
        # Function ids outside bytecode live in exactly these fields: every function record's own Id, and each
        # class's MethodTable, FactoryRefs and BehaviorRefs. Patch only there - never scan raw bytes (line-number
        # and variable-position tables can hold the same numbers by coincidence and must stay untouched).
        fixed = set()
        def fix_at(i, label):
            if i in fixed:
                return
            v = struct.unpack_from('<i', gen, i)[0]
            if 0 <= v < 0x100000 and v in remap:
                mb[i - base:i - base + 4] = u32(remap[v]); patched.append((label, hex(i), v, remap[v])); fixed.add(i)
        for f in mod['m']['functions']:
            fix_at(f['id_offset'], 'function-id')
        for c in mod['m']['classes']:
            for (rn, a0, b0) in c['ref_regions']:
                for i in range(a0, b0 - 3):
                    if (i - a0) % 4 == 0:
                        fix_at(i, 'class-' + rn)
        mod_blobs.append(bytes(mb))

    # 3. Tables
    out_tables = []
    for ti in range(7):
        ts, tg = ps['tables'][ti], pg['tables'][ti]
        srows, grows = rows_raw(stock, ts), rows_raw(gen, tg)
        keep = []
        for r, raw in zip(tg['rows'], grows):
            if ti in (1, 3):
                k = r['key']
                if (ti, k) in shared_same:
                    continue
                if k in remap:
                    raw[0:4] = u32(remap[k])
            elif ti == 6:
                k = r['key'] & M64
                tid = R.as_i32((k >> 1) & 0xFFFFFFFF)
                off = offset_fix.get((tid, k >> 33), k >> 33)
                nt = remap.get(tid, tid)
                nk = ((nt & 0xFFFFFFFF) << 1 | off << 33 | 1) & M64
                raw[0:8] = struct.pack('<Q', nk)
                sname = sprops.get(R.as_i32(nt), {}).get(off)
                if sname is not None:
                    assert sname == r['value']['name'], f'property key clash: {r["value"]["name"]} vs stock {sname}'
                    continue    # stock already has this exact row
                old = R.as_i32(r['value']['old_type_id'])
                if old in remap:
                    raw[-4:] = u32(remap[old])
            keep.append(raw)
        if ti in (0, 2, 4, 6):
            sk = {r['key'] for r in ts['rows']}
            gk = {struct.unpack_from('<q', bytes(x))[0] for x in keep}
            assert not (sk & gk), f'pointer key collision in table {ti}'
        if ti in (1, 3):
            sk = {r['key'] for r in ts['rows']}
            gk = {struct.unpack_from('<i', bytes(x))[0] for x in keep}
            assert not (sk & gk), f'id collision left in table {ti}'
        body = b''.join(bytes(x) for x in srows) + b''.join(bytes(x) for x in keep)
        out_tables.append(u32(len(srows) + len(keep)) + body)
        assert ts['entries_start'] - ts['offset'] == 4

    # 4. Assemble
    header = stock[:0x14] + u32(len(ps['mods']) + len(keep_mods))
    out = header + stock[24:ps['tail']] + b''.join(mod_blobs) + b''.join(out_tables)
    return out, remap, patched, stubs

def verify(stock, gen, out):
    """Every stock and mod function must resolve to exactly the same references after merging."""
    def table(p):
        out = {}
        for m in p['modules']:
            for i, f in enumerate(m['functions']):
                out[(m['name'], f['qualified'], i)] = [(r['kind'], r.get('target_name') or r.get('name') or r.get('type_name') or r.get('text') or r.get('property_name'), r.get('module'), r.get('namespace'), r.get('resolved', True)) for r in f['resolved_references']]
        return out
    ps, pg, pm = (R.parse_cache(x, l) for x, l in ((stock, 's'), (gen, 'g'), (out, 'm')))
    rs, rg, rm = table(ps), table(pg), table(pm)
    stock_names = {m['name'] for m in ps['modules']}
    rg = {k: v for k, v in rg.items() if k[0] not in stock_names}
    bad = [k for k in list(rs) + list(rg) if (rs.get(k) if k in rs else rg[k]) != rm.get(k)]
    kept = len({k[0] for k in rg})
    assert pm['counts']['modules'] == ps['counts']['modules'] + kept
    assert pm['counts']['unresolved_call_operands'] == 0
    assert not bad, f'{len(bad)} functions resolve differently after merge, e.g. {bad[:3]}'
    return pm['counts']

def apply_stock_patches(out, path):
    """Optional: a mod can change single numbers inside stock functions (mod.json "patches").
    Each entry is checked against the value it expects; a mismatch aborts the build (game code differs)."""
    import json
    if not path or not os.path.exists(path):
        return out
    entries = json.load(open(path, encoding='utf-8-sig'))
    if not entries:
        return out
    pm = R.parse_cache(out, 'm')
    funcs = {f['qualified']: f for m in pm['modules'] for f in m['functions']}
    buf = bytearray(out)
    for e in entries:
        f = funcs.get(e['function'])
        assert f is not None, 'patch target not found: ' + e['function']
        off = f['bytecode_offset'] + int(e['dword']) * 4
        cur = struct.unpack_from('<i', buf, off)[0]
        assert cur == int(e['expect']), f"patch {e['function']}: found {cur}, expected {e['expect']} (game code changed)"
        struct.pack_into('<i', buf, off, int(e['set']))
        print('  stock patch', e['function'], cur, '->', e['set'])
    return bytes(buf)

if __name__ == '__main__':
    stock = open(sys.argv[1], 'rb').read(); gen = open(sys.argv[2], 'rb').read()
    out, remap, patched, stubs = merge(stock, gen)
    out = apply_stock_patches(out, sys.argv[4] if len(sys.argv) > 4 else None)
    if stubs: print('dropped stand-in modules:', stubs)
    counts = verify(stock, gen, out)
    print('verified:', counts['modules'], 'modules,', counts['functions'], 'functions, all references unchanged')
    open(sys.argv[3], 'wb').write(out)
    print('remap', {k: v for k, v in remap.items()})
    for p in patched: print('  patched', p)
    print('wrote', sys.argv[3], len(out), hashlib.sha256(out).hexdigest().upper())
