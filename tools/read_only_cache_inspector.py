#!/usr/bin/env python3
"""Read-only, GORE-shaped inspector for VHOLUME PrecompiledScript.Cache files.

This tool is a static byte walker. It does not launch, attach to, patch, verify,
reinstall, or modify VHOLUME. It never calls Steam, loads UE4SS, or writes a
cache. Output JSON may be written only outside the installed VHOLUME directory.

The wire shapes are a hypothesis borrowed from pinned GORE source
(crates/gore-as/src/cache/{header,wire,walk_modules,model,tables,types}.rs at
ba14759c8e6d80f25b20418fb41c9e6d9598e003). VHOLUME's BuildIdentifier is 4, not
GORE's qualified 0x9e377abe, so this tool deliberately does NOT call
CacheHeader::parse() or claim GORE admission. A successful exact-EOF walk is
evidence that the wire shapes fit these bytes; it is not proof of compiler,
binding, opcode, runtime, or current-build compatibility.

Commands:
  inspect     --cache PATH [--label LABEL] [--output PATH]
  csv         --cache PATH --label LABEL --output PATH
  diff        --clean PATH --v041 PATH --v09 PATH [--output PATH]
  patch-map   --zip PATH --source-cache PATH [--target-cache PATH] [--output PATH]
  selftest
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import pathlib
import re
import struct
import sys
import zipfile
from typing import Any, Optional

from gore_opcode_table import OPCODES

GAME_ROOT = pathlib.Path(__import__("os").environ.get("VHOLUME_GAME_ROOT", "<no-game-root>"))
PATCH_MAGIC = b"IRPATCH1"
PATCH_HEADER_SIZE = 84
CACHE_HEADER_SIZE = 24
DATA_TYPE_SIZE = 36
MAX_STRING_UNITS = 1_000_000
MAX_COUNT = 50_000_000
N_TAIL_TABLES = 7

MIN_MODULE_ENTRY_BYTES = 60
MIN_FUNCTION_BYTES = 120
MIN_CLASS_BYTES = 64
MIN_PROPERTY_BYTES = 52
MIN_ENUM_BYTES = 16
MIN_GLOBAL_BYTES = 48
MIN_IMPORT_BYTES = 60

TAIL_TABLE_NAMES = [
    "TypeReferences",
    "TypeIdReferenceToPointer",
    "FunctionReferences",
    "FunctionIdReferenceToPointer",
    "GlobalReferences",
    "StaticNames",
    "PropertyReferences",
]

INTEREST_TERMS = [
    "UScriptWorldSubsystem",
    "UScriptGameInstanceSubsystem",
    "OnWorldBeginPlay",
    "OnWorldBeginPlay_Implementation",
    "PollMainMenu",
    "PollSettings",
    "StartRace",
    "InjectInto",
    "TickMenu",
    "TickSettings",
    "MainMenu",
    "Widget::GetAllWidgetsOfClass",
    "UMainMenu",
    "GetAllWidgetsOfClass",
    "StaticClass",
    "LoadLevel",
    "GetActiveMapList",
    "MenuFlow_ShowToasterRaw",
    "HELLO TEST",
]


class ParseFailure(ValueError):
    """Named, bounded parse failure; never a guessed fallback."""


def digest_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest().upper()


def hash_file(path: pathlib.Path, chunk_size: int = 1 << 20) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        while True:
            chunk = fh.read(chunk_size)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest().upper()


def normalize(path: pathlib.Path) -> str:
    return path.resolve(strict=False).as_posix().casefold().rstrip("/")


def inside_installed_game(path: pathlib.Path) -> bool:
    target = normalize(path)
    root = normalize(GAME_ROOT)
    return target == root or target.startswith(root + "/")


def refuse_game_path(path: pathlib.Path, purpose: str) -> None:
    if inside_installed_game(path):
        raise ParseFailure(f"refused {purpose} inside installed VHOLUME directory: {path}")


def read_all(path: pathlib.Path) -> tuple[bytes, dict[str, Any]]:
    """Open an explicit path read-only and return bytes plus exact identity."""
    refuse_game_path(path, "input read")
    data = path.read_bytes()
    identity = {
        "path": str(path),
        "bytes": len(data),
        "sha256": digest_bytes(data),
    }
    return data, identity


class Cursor:
    """Bounded little-endian cursor matching the pinned GORE wire primitives."""

    def __init__(self, data: bytes, pos: int = 0, field: str = "cursor") -> None:
        self.data = data
        self.pos = pos
        self.field = field

    def remaining(self) -> int:
        return max(0, len(self.data) - self.pos)

    def need(self, n: int, field: Optional[str] = None) -> None:
        if n < 0 or self.pos + n > len(self.data):
            raise ParseFailure(
                f"{field or self.field}: unexpected end at {self.pos:#x}, "
                f"need {n}, have {self.remaining()}"
            )

    def skip(self, n: int, field: Optional[str] = None) -> int:
        start = self.pos
        self.need(n, field)
        self.pos += n
        return start

    def i32(self, field: Optional[str] = None) -> tuple[int, int]:
        start = self.pos
        self.need(4, field)
        value = struct.unpack_from("<i", self.data, self.pos)[0]
        self.pos += 4
        return value, start

    def u32(self, field: Optional[str] = None) -> tuple[int, int]:
        start = self.pos
        self.need(4, field)
        value = struct.unpack_from("<I", self.data, self.pos)[0]
        self.pos += 4
        return value, start

    def i64(self, field: Optional[str] = None) -> tuple[int, int]:
        start = self.pos
        self.need(8, field)
        value = struct.unpack_from("<q", self.data, self.pos)[0]
        self.pos += 8
        return value, start

    def bool4(self, field: Optional[str] = None) -> tuple[bool, int]:
        value, start = self.i32(field)
        if value not in (0, 1):
            raise ParseFailure(f"{field or 'bool'}: non-canonical bool {value} at {start:#x}")
        return bool(value), start

    def count(self, field: str, minimum_element_bytes: int = 0) -> tuple[int, int]:
        value, start = self.i32(field)
        if not (0 <= value <= MAX_COUNT):
            raise ParseFailure(f"{field}: implausible count {value} at {start:#x}")
        if minimum_element_bytes:
            need = value * minimum_element_bytes
            if need > self.remaining():
                raise ParseFailure(
                    f"{field}: count {value} needs at least {need} bytes at {self.pos:#x}, "
                    f"have {self.remaining()}"
                )
        return value, start

    def fstring(self, field: Optional[str] = None) -> tuple[str, int, int]:
        """UE FString: i32 total length including terminal NUL; negative is UTF-16."""
        length, start = self.i32(field)
        if length == 0:
            return "", start, start + 4
        if length > 0:
            if length > MAX_STRING_UNITS + 1:
                raise ParseFailure(f"{field or 'FString'}: length {length} too large at {start:#x}")
            self.need(length, field)
            raw = self.data[self.pos : self.pos + length]
            if raw[-1] != 0 or 0 in raw[:-1]:
                raise ParseFailure(f"{field or 'FString'}: invalid NUL layout at {start:#x}")
            self.pos += length
            return raw[:-1].decode("cp1252", "replace"), start, self.pos
        units = -length
        if not (1 <= units <= MAX_STRING_UNITS + 1):
            raise ParseFailure(f"{field or 'FString'}: UTF-16 length {length} too large at {start:#x}")
        self.need(units * 2, field)
        raw = self.data[self.pos : self.pos + units * 2]
        u = [struct.unpack_from("<H", raw, i)[0] for i in range(0, len(raw), 2)]
        if u[-1] != 0 or 0 in u[:-1]:
            raise ParseFailure(f"{field or 'FString'}: invalid UTF-16 NUL at {start:#x}")
        self.pos += units * 2
        try:
            text = "".join(chr(x) for x in u[:-1])
        except Exception as exc:  # pragma: no cover - chr cannot fail here
            raise ParseFailure(f"{field or 'FString'}: UTF-16 decode failed") from exc
        return text, start, self.pos

    def sia_bytes(self, field: Optional[str] = None) -> tuple[bytes, int, int]:
        """FStringInArchive: i32 chars; if >0 consume chars+1 bytes with trailing NUL."""
        length, start = self.i32(field)
        if length == 0:
            return b"", start, start + 4
        if length < 0 or length > MAX_STRING_UNITS:
            raise ParseFailure(f"{field or 'SIA'}: implausible length {length} at {start:#x}")
        total = length + 1
        self.need(total, field)
        raw = self.data[self.pos : self.pos + total]
        if raw[-1] != 0 or 0 in raw[:-1]:
            raise ParseFailure(f"{field or 'SIA'}: invalid NUL layout at {start:#x}")
        self.pos += total
        return raw[:-1], start, self.pos

    def sia(self, field: Optional[str] = None) -> tuple[str, int, int]:
        raw, start, end = self.sia_bytes(field)
        return raw.decode("cp1252", "replace"), start, end

    def sia_array(self, field: str) -> tuple[list[tuple[str, int, int]], int]:
        n, count_start = self.count(field, 4)
        rows: list[tuple[str, int, int]] = []
        for _ in range(n):
            rows.append(self.sia(field))
        return rows, count_start

    def fixed_array(self, elem: int, field: str) -> tuple[int, int, int]:
        n, count_start = self.count(field, elem)
        start = self.pos
        self.skip(n * elem, field)
        return n, start, self.pos

    def i32_array(self, field: str) -> tuple[list[int], int, int]:
        """Return (values, count_offset, first_value_offset)."""
        n, count_start = self.count(field, 4)
        start = self.pos
        values = [self.i32(field)[0] for _ in range(n)]
        return values, count_start, start

    def data_type(self, field: str) -> dict[str, Any]:
        start = self.pos
        flags = [self.bool4(field)[0] for _ in range(6)]
        type_info, _ = self.i64(field)
        token, _ = self.i32(field)
        if self.pos - start != DATA_TYPE_SIZE:
            raise ParseFailure(f"{field}: DataType width mismatch at {start:#x}")
        return {
            "offset": start,
            "is_reference": flags[0],
            "is_object_const": flags[1],
            "is_object_handle": flags[2],
            "is_read_only": flags[3],
            "is_auto": flags[4],
            "if_handle_then_const": flags[5],
            "type_info": type_info,
            "token": token,
        }


MASK64 = (1 << 64) - 1


def as_i32(value: int) -> int:
    value &= 0xFFFFFFFF
    return value - 0x100000000 if value & 0x80000000 else value


def as_i64(value: int) -> int:
    value &= MASK64
    return value - (1 << 63) if value & (1 << 63) else value


MAX_DISASSEMBLED_INSTRUCTIONS = 1_048_576
MAX_DISASSEMBLY_PROJECTED_HEAP_BYTES = 128 * 1024 * 1024
TWO_OPERAND_VECTOR_FORMATS = {
    "rW_DW_ARG", "wW_DW_ARG", "wW_QW_ARG", "wW_rW_DW_ARG", "QW_DW_ARG",
    "rW_QW_ARG", "W_DW_ARG", "rW_W_DW_ARG", "rW_DW_DW_ARG",
}


def disassemble_bc(bc: list[int]) -> list[dict[str, Any]]:
    """Decode a dword bytecode stream with the pinned GORE opcode table.

    Operand extraction mirrors pinned `gore-as/src/cache/disasm.rs` exactly:
    word operands occupy instruction-relative dword slots 0/1, while DW/QW
    operands start at relative dword 1. Unknown opcodes, zero-width meta tokens,
    truncation, and the pinned resource limits are named failures.
    """
    count = 0
    projected = 0
    i = 0
    while i < len(bc):
        opcode = bc[i] & 0xFF
        info = OPCODES.get(opcode)
        if info is None:
            raise ParseFailure(f"bytecode: unknown opcode {opcode} at dword {i} ({i * 4:#x})")
        name, fmt, size = info
        have = len(bc) - i
        if size == 0 or size > have:
            raise ParseFailure(
                f"bytecode: truncated {name} at dword {i}: need {max(1, size)} dwords, have {have}"
            )
        count += 1
        if count > MAX_DISASSEMBLED_INSTRUCTIONS:
            raise ParseFailure(
                f"bytecode: instruction limit {MAX_DISASSEMBLED_INSTRUCTIONS} exceeded at dword {i}"
            )
        operand_vecs = 0 if fmt in ("INFO", "NO_ARG") else (2 if fmt in TWO_OPERAND_VECTOR_FORMATS else 1)
        projected += 88 + operand_vecs * 64
        if projected > MAX_DISASSEMBLY_PROJECTED_HEAP_BYTES:
            raise ParseFailure(
                f"bytecode: projected heap limit {MAX_DISASSEMBLY_PROJECTED_HEAP_BYTES} exceeded at dword {i}"
            )
        i += size

    out: list[dict[str, Any]] = []
    i = 0
    while i < len(bc):
        opcode = bc[i] & 0xFF
        name, fmt, size = OPCODES[opcode]
        g = lambda rel: bc[i + rel] & 0xFFFFFFFF  # noqa: E731 - instruction-relative helper
        w_hi = lambda dw: (dw >> 16) & 0xFFFF  # noqa: E731
        w_lo = lambda dw: dw & 0xFFFF  # noqa: E731
        qw = lambda lo, hi: lo | (hi << 32)  # noqa: E731

        words: list[tuple[int, int]] = []  # (u16 value, absolute dword index)
        dwords: list[tuple[int, int]] = []  # (u32 value, absolute dword index)
        qwords: list[tuple[int, int]] = []  # (u64 value, absolute first dword index)

        def add_word(rel: int, value: int) -> None:
            words.append((value, i + rel))

        def add_dword(rel: int) -> None:
            dwords.append((g(rel), i + rel))

        def add_qword(rel: int) -> None:
            qwords.append((qw(g(rel), g(rel + 1)), i + rel))

        if fmt in ("INFO", "NO_ARG"):
            pass
        elif fmt in ("W_ARG", "wW_ARG", "rW_ARG"):
            add_word(0, w_hi(g(0)))
        elif fmt == "DW_ARG":
            add_dword(1)
        elif fmt in ("rW_DW_ARG", "wW_DW_ARG", "W_DW_ARG"):
            add_word(0, w_hi(g(0)))
            add_dword(1)
        elif fmt == "QW_ARG":
            add_qword(1)
        elif fmt == "DW_DW_ARG":
            add_dword(1)
            add_dword(2)
        elif fmt == "wW_rW_rW_ARG":
            add_word(0, w_hi(g(0)))
            add_word(1, w_lo(g(1)))
            add_word(1, w_hi(g(1)))
        elif fmt in ("wW_QW_ARG", "rW_QW_ARG"):
            add_word(0, w_hi(g(0)))
            add_qword(1)
        elif fmt in ("wW_rW_ARG", "rW_rW_ARG", "wW_W_ARG", "W_rW_ARG"):
            add_word(0, w_hi(g(0)))
            add_word(1, w_lo(g(1)))
        elif fmt in ("wW_rW_DW_ARG", "rW_W_DW_ARG"):
            add_word(0, w_hi(g(0)))
            add_word(1, w_lo(g(1)))
            add_dword(2)
        elif fmt == "QW_DW_ARG":
            add_qword(1)
            add_dword(3)
        elif fmt == "rW_DW_DW_ARG":
            add_word(0, w_hi(g(0)))
            add_dword(1)
            add_dword(2)
        else:
            raise ParseFailure(f"bytecode: unsupported operand format {fmt} for {name} at dword {i}")
        out.append(
            {
                "offset_dw": i,
                "byte_offset": i * 4,
                "name": name,
                "fmt": fmt,
                "size_dwords": size,
                "words": words,
                "dwords": dwords,
                "qwords": qwords,
                "operand_count": len(words) + len(dwords) + len(qwords),
            }
        )
        i += size
    if len(out) != count:
        raise ParseFailure(f"bytecode: preflight counted {count} instructions but decoded {len(out)}")
    return out


def build_reference_maps(tables: list[dict[str, Any]]) -> dict[str, Any]:
    """Build pointer/id lookup maps from the seven decoded tail tables."""
    type_by_ptr: dict[int, dict[str, Any]] = {}
    typeid_to_ptr: dict[int, int] = {}
    func_by_ptr: dict[int, dict[str, Any]] = {}
    funcid_to_ptr: dict[int, int] = {}
    global_by_ptr: dict[int, dict[str, Any]] = {}
    static_names: list[str] = []
    prop_by_key: dict[int, dict[str, Any]] = {}
    for t in tables:
        idx = t["index"]
        if idx == 0:
            for row in t["rows"]:
                type_by_ptr[row["key"]] = row["value"]
        elif idx == 1:
            for row in t["rows"]:
                typeid_to_ptr[row["key"]] = row["value"]
        elif idx == 2:
            for row in t["rows"]:
                func_by_ptr[row["key"]] = row["value"]
        elif idx == 3:
            for row in t["rows"]:
                funcid_to_ptr[row["key"]] = row["value"]
        elif idx == 4:
            for row in t["rows"]:
                global_by_ptr[row["key"]] = row["value"]
        elif idx == 5:
            static_names = [row["value"] for row in t["rows"]]
        elif idx == 6:
            for row in t["rows"]:
                prop_by_key[row["key"]] = row["value"]
    return {
        "type_by_ptr": type_by_ptr,
        "typeid_to_ptr": typeid_to_ptr,
        "func_by_ptr": func_by_ptr,
        "funcid_to_ptr": funcid_to_ptr,
        "global_by_ptr": global_by_ptr,
        "static_names": static_names,
        "prop_by_key": prop_by_key,
    }


ID_CALL_OPCODES = ("CALL", "CALLINTF", "CALLBND")
PTR_CALL_OPCODES = ("CALLSYS", "Thiscall1")
GLOBAL_PTR_OPCODES = (
    "PshGPtr", "PshG4", "LdGRdR4", "LDG", "CpyVtoG4", "CpyGtoV4", "SetG4",
)
DECODE_CONFIDENCE = {
    "call": "pinned_gore_decompile_call_semantics_applied_to_vholume_bytes",
    "member": "pinned_gore_decompile_member_semantics_applied_to_vholume_bytes",
    "global": "pinned_gore_reference_chain_plus_opcode_name_inference",
    "type": "pinned_gore_reference_chain_plus_opcode_name_inference",
    "static": "pinned_gore_static_name_accessor_convention_plus_call_argument_inference",
}


def ref_base(kind: str, instruction: str, ins: dict[str, Any], base: int, confidence: str) -> dict[str, Any]:
    return {
        "kind": kind,
        "instruction": instruction,
        "instruction_byte_offset": base + ins["byte_offset"],
        "instruction_dword_offset": base + ins["byte_offset"] // 4,
        "decode_confidence": confidence,
        "evidence_kind": "static_byte_walk_not_runtime_binding_proof",
    }


def resolve_function_references(f: dict[str, Any], maps: dict[str, Any]) -> list[dict[str, Any]]:
    """Resolve semantic bytecode operands through the cache's own tail tables.

    Call and member semantics follow pinned GORE `decompile.rs`. Global/type/static
    semantics follow the pinned GORE `refs.rs` chains plus opcode-name inference;
    those rows are marked as inference rather than direct VHOLUME binding proof.
    """
    refs: list[dict[str, Any]] = []
    instrs = disassemble_bc(f["bytecode_values"])
    f["disassembly_instruction_count"] = len(instrs)
    f["call_instruction_count"] = 0
    f["unresolved_call_operand_count"] = 0
    base = f["bytecode_offset"]
    pending_const: Optional[tuple[int, int]] = None

    for ins in instrs:
        name = ins["name"]
        if name == "PshC4" and ins["dwords"]:
            pending_const = (as_i32(ins["dwords"][0][0]), base + ins["dwords"][0][1] * 4)

        resolved_name: Optional[str] = None
        if name in ID_CALL_OPCODES:
            f["call_instruction_count"] += 1
            for value, dword_index in ins["dwords"]:
                func_id = as_i32(value)
                ptr = maps["funcid_to_ptr"].get(func_id)
                target = maps["func_by_ptr"].get(ptr) if ptr is not None else None
                if ptr is None or target is None:
                    f["unresolved_call_operand_count"] += 1
                    continue
                resolved_name = target.get("name")
                row = ref_base("function_id", name, ins, base, DECODE_CONFIDENCE["call"])
                row.update(
                    {
                        "operand_byte_offset": base + dword_index * 4,
                        "id": func_id,
                        "pointer": ptr,
                        "name": resolved_name,
                        "namespace": target.get("namespace"),
                        "module": target.get("module"),
                        "is_method": target.get("is_method"),
                        "unresolved": False,
                    }
                )
                refs.append(row)
        elif name in PTR_CALL_OPCODES:
            f["call_instruction_count"] += 1
            for value, dword_index in ins["qwords"]:
                ptr = as_i64(value)
                target = maps["func_by_ptr"].get(ptr)
                if target is None:
                    f["unresolved_call_operand_count"] += 1
                    continue
                resolved_name = target.get("name")
                row = ref_base("function_pointer", name, ins, base, DECODE_CONFIDENCE["call"])
                row.update(
                    {
                        "operand_byte_offset": base + dword_index * 4,
                        "pointer": ptr,
                        "name": resolved_name,
                        "namespace": target.get("namespace"),
                        "module": target.get("module"),
                        "is_method": target.get("is_method"),
                        "unresolved": False,
                    }
                )
                refs.append(row)
        elif name in GLOBAL_PTR_OPCODES:
            for value, dword_index in ins["qwords"]:
                ptr = as_i64(value)
                target = maps["global_by_ptr"].get(ptr)
                if target is None:
                    continue
                row = ref_base("global_pointer", name, ins, base, DECODE_CONFIDENCE["global"])
                row.update(
                    {
                        "operand_byte_offset": base + dword_index * 4,
                        "pointer": ptr,
                        "name": target.get("name"),
                        "module": target.get("module"),
                        "namespace": target.get("namespace"),
                        "is_string": target.get("is_string"),
                    }
                )
                refs.append(row)
        elif name == "OBJTYPE":
            for value, dword_index in ins["qwords"]:
                ptr = as_i64(value)
                target = maps["type_by_ptr"].get(ptr)
                if target is None:
                    continue
                row = ref_base("type_pointer", name, ins, base, DECODE_CONFIDENCE["type"])
                row.update(
                    {
                        "operand_byte_offset": base + dword_index * 4,
                        "pointer": ptr,
                        "type_name": target.get("name"),
                        "module": target.get("module"),
                        "namespace": target.get("namespace"),
                    }
                )
                refs.append(row)
        elif name == "TYPEID":
            for value, dword_index in ins["dwords"]:
                type_id = as_i32(value)
                ptr = maps["typeid_to_ptr"].get(type_id)
                target = maps["type_by_ptr"].get(ptr) if ptr is not None else None
                if target is None:
                    continue
                row = ref_base("type_id", name, ins, base, DECODE_CONFIDENCE["type"])
                row.update(
                    {
                        "operand_byte_offset": base + dword_index * 4,
                        "id": type_id,
                        "pointer": ptr,
                        "type_name": target.get("name"),
                        "module": target.get("module"),
                        "namespace": target.get("namespace"),
                    }
                )
                refs.append(row)
        elif name in ("LoadThisR", "LoadRObjR") and ins["dwords"]:
            type_id = as_i32(ins["dwords"][0][0])
            word_index = 0 if name == "LoadThisR" else 1
            if len(ins["words"]) > word_index:
                offset = ins["words"][word_index][0]
                ptr = maps["typeid_to_ptr"].get(type_id)
                type_name = maps["type_by_ptr"].get(ptr, {}).get("name") if ptr is not None else None
                key_u = (((type_id & MASK64) << 1) | ((offset & MASK64) << 33) | 1) & MASK64
                prop = maps["prop_by_key"].get(as_i64(key_u))
                row = ref_base("member", name, ins, base, DECODE_CONFIDENCE["member"])
                row.update(
                    {
                        "operand_byte_offset": base + ins["dwords"][0][1] * 4,
                        "type_id": type_id,
                        "type_pointer": ptr,
                        "type_name": type_name,
                        "byte_offset": offset,
                        "property_key": as_i64(key_u),
                        "property_name": prop.get("name") if prop else None,
                        "property_old_type_id": prop.get("old_type_id") if prop else None,
                    }
                )
                refs.append(row)

        if resolved_name == "__STATIC_NAME" and pending_const is not None:
            static_id, const_offset = pending_const
            text = maps["static_names"][static_id] if 0 <= static_id < len(maps["static_names"]) else None
            row = ref_base("static_name", name, ins, base, DECODE_CONFIDENCE["static"])
            row.update(
                {
                    "id": static_id,
                    "argument_byte_offset": const_offset,
                    "text": text,
                    "resolved": text is not None,
                }
            )
            refs.append(row)
        if name in ID_CALL_OPCODES + PTR_CALL_OPCODES:
            pending_const = None
    return refs


def read_function(c: Cursor, scope: str, kind: str) -> dict[str, Any]:
    start = c.pos
    name, name_off, _ = c.sia("Function.Name")
    namespace, ns_off, _ = c.sia("Function.Namespace")
    ret = c.data_type("Function.ReturnType")
    ptypes = [c.data_type("Function.ParameterTypes") for _ in range(c.count("Function.ParameterTypes", DATA_TYPE_SIZE)[0])]
    pnames, _ = c.sia_array("Function.ParameterNames")
    pflags, _, _ = c.i32_array("Function.ParameterFlags")
    defaults, _ = c.sia_array("Function.ParameterDefaultArgs")
    traits, _ = c.i32("Function.FunctionTraits")
    bc, bc_count_off, bc_off = c.i32_array("Function.ByteCode")
    refs_values, refs_off, refs_end = c.i32_array("Function.ByteCodeReferences")
    refs_end = c.pos
    refs_n = len(refs_values)
    variable_space, _ = c.i32("Function.VariableSpace")
    obj_types_n, obj_types_off, _ = c.fixed_array(8, "Function.ObjVariableTypes")
    obj_pos, _, _ = c.i32_array("Function.ObjVariablePos")
    obj_heap, _ = c.i32("Function.ObjVariablesOnHeap")
    vpp_n, _, _ = c.fixed_array(4, "Function.VariableInfoProgramPos")
    vo_n, _, _ = c.fixed_array(4, "Function.VariableInfoOffset")
    vx_n, _, _ = c.fixed_array(4, "Function.VariableInfoOption")
    stack_needed, _ = c.i32("Function.StackNeeded")
    _id_at = c.pos
    func_id, _ = c.i32("Function.Id")
    declared_at, _ = c.i32("Function.DeclaredAt")
    lines, _, _ = c.i32_array("Function.LineNumbers")
    is_ufunction, ufunc_off = c.bool4("Function.bIsUFunction")
    ufunc_name = None
    meta_spec: list[str] = []
    meta_values: list[str] = []
    ufunc_tail: Optional[int] = None
    if is_ufunction:
        ufunc_name, _, _ = c.sia("Function.UnrealFunctionName")
        meta_spec = [x[0] for x in c.sia_array("Function.UF.MetaSpec")[0]]
        meta_values = [x[0] for x in c.sia_array("Function.UF.MetaValues")[0]]
        ufunc_tail = c.skip(18 * 4, "Function.UF.18bool")
    if bc_off + len(bc) * 4 > c.pos:
        raise ParseFailure(f"{scope}::{name}: bytecode range exceeds function record")
    if refs_end > c.pos:
        raise ParseFailure(f"{scope}::{name}: bytecode-reference range exceeds function record")
    _fid_off = _id_at
    return {
        "id_offset": _fid_off,
        "kind": kind,
        "scope": scope,
        "name": name,
        "name_offset": name_off,
        "namespace": namespace,
        "namespace_offset": ns_off,
        "qualified": f"{scope}::{namespace + '::' if namespace else ''}{name}",
        "record_offset": start,
        "record_end": c.pos,
        "return_type": ret,
        "parameter_types": ptypes,
        "parameter_names": [{"value": x[0], "offset": x[1]} for x in pnames],
        "parameter_flags": pflags,
        "parameter_defaults": [x[0] for x in defaults],
        "function_traits": traits,
        "bytecode_count_offset": bc_count_off,
        "bytecode_offset": bc_off,
        "bytecode_end": bc_off + len(bc) * 4,
        "bytecode_dwords": len(bc),
        "bytecode_sha256": digest_bytes(struct.pack(f"<{len(bc)}i", *bc)),
        "bytecode_preview": bc[:16],
        "bytecode_values": bc,
        "bytecode_reference_count": refs_n,
        "bytecode_reference_offset": refs_off,
        "bytecode_reference_end": refs_end,
        "bytecode_reference_values": refs_values,
        "resolved_references": [],
        "variable_space": variable_space,
        "obj_variable_type_count": obj_types_n,
        "obj_variable_positions": obj_pos,
        "obj_variables_on_heap": obj_heap,
        "variable_info_counts": [vpp_n, vo_n, vx_n],
        "stack_needed": stack_needed,
        "id": func_id,
        "declared_at": declared_at,
        "line_numbers": lines,
        "is_ufunction": is_ufunction,
        "unreal_function_name": ufunc_name,
        "meta_spec": meta_spec,
        "meta_values": meta_values,
        "ufunction_tail_offset": ufunc_tail,
    }


def read_property(c: Cursor) -> dict[str, Any]:
    start = c.pos
    name, name_off, _ = c.sia("Property.Name")
    ty = c.data_type("Property.Type")
    private, _ = c.bool4("Property.bIsPrivate")
    protected, _ = c.bool4("Property.bIsProtected")
    is_uproperty, _ = c.bool4("Property.bIsUnreal")
    meta_spec: list[str] = []
    meta_values: list[str] = []
    flags: dict[str, Any] = {}
    if is_uproperty:
        meta_spec = [x[0] for x in c.sia_array("Property.UP.MetaSpec")[0]]
        meta_values = [x[0] for x in c.sia_array("Property.UP.MetaValues")[0]]
        for key in (
            "bBlueprintReadable", "bBlueprintWritable", "bEditAnywhere", "bEditDefaultsOnly",
            "bEditInstanceOnly", "bVisibleAnywhere", "bVisibleDefaultsOnly", "bVisibleInstanceOnly",
            "bTransient",
        ):
            flags[key] = c.bool4("Property.UP.9bool")[0]
        flags["bReplicated"] = c.bool4("Property.UP.bReplicated")[0]
        flags["bSkipReplication"] = c.bool4("Property.UP.bSkipReplication")[0]
        flags["bSkipSerialization"] = c.bool4("Property.UP.bSkipSerialization")[0]
        flags["bSaveGame"] = c.bool4("Property.UP.bSaveGame")[0]
        if flags["bReplicated"]:
            flags["ReplicationCondition"] = c.i32("Property.UP.ReplicationCondition")[0]
            flags["bRepNotify"] = c.bool4("Property.UP.bRepNotify")[0]
        flags["bConfig"] = c.bool4("Property.UP.bConfig")[0]
        flags["bInterp"] = c.bool4("Property.UP.bInterp")[0]
        flags["bAssetRegistrySearchable"] = c.bool4("Property.UP.bAssetRegistrySearchable")[0]
    return {
        "name": name,
        "name_offset": name_off,
        "offset": start,
        "end": c.pos,
        "type": ty,
        "is_private": private,
        "is_protected": protected,
        "is_uproperty": is_uproperty,
        "uproperty": flags if is_uproperty else None,
        "meta_spec": meta_spec,
        "meta_values": meta_values,
    }


def read_class(c: Cursor, module: str, functions: list[dict[str, Any]]) -> dict[str, Any]:
    start = c.pos
    name, name_off, _ = c.sia("Class.Name")
    namespace, ns_off, _ = c.sia("Class.Namespace")
    flags, _ = c.i32("Class.Flags")
    scope = f"{module}.{namespace + '::' if namespace else ''}{name}"
    props = [read_property(c) for _ in range(c.count("Class.Properties", MIN_PROPERTY_BYTES)[0])]
    method_start = len(functions)
    for _ in range(c.count("Class.Methods", MIN_FUNCTION_BYTES)[0]):
        functions.append(read_function(c, scope, "ClassMethod"))
    methods = functions[method_start:]
    _mt_at = c.pos
    method_table, _, _ = c.i32_array("Class.MethodTable")
    _mt_end = c.pos
    derived_from, _ = c.i64("Class.DerivedFrom")
    shadow_type, _ = c.i64("Class.ShadowType")
    for _ in range(c.count("Class.Constructors", MIN_FUNCTION_BYTES)[0]):
        functions.append(read_function(c, scope, "Constructor"))
    ctors = functions[method_start + len(methods) :]
    _fr_at = c.pos
    factory_n, _, _ = c.fixed_array(8, "Class.FactoryRefs")
    _br_at = c.pos
    behavior_refs_n, _, _ = c.fixed_array(8, "Class.BehaviorRefs")
    _br_end = c.pos
    for _ in range(c.count("Class.BehaviorFunctions", MIN_FUNCTION_BYTES)[0]):
        functions.append(read_function(c, scope, "Behavior"))
    behaviors = functions[method_start + len(methods) + len(ctors) :]
    _, _, _ = c.fixed_array(4, "Class.BehaviorFunctionTypes")
    in_preprocessor, pre_off = c.bool4("Class.bInPreprocessor")
    super_class = None
    code_super_class = None
    class_flags: list[bool] = []
    config_name = None
    static_class_gv_name = None
    placeable = None
    compose_onto = None
    meta_spec: list[str] = []
    meta_values: list[str] = []
    if in_preprocessor:
        super_class, _, _ = c.sia("Class.SuperClass")
        code_super_class, _, _ = c.sia("Class.CodeSuperClass")
        class_flags = [c.bool4("Class.PreprocessorFlags")[0] for _ in range(7)]
        config_name, _, _ = c.sia("Class.ConfigName")
        static_class_gv_name, _, _ = c.sia("Class.StaticClassGVName")
        placeable = c.bool4("Class.bPlaceable")[0]
        meta_spec = [x[0] for x in c.sia_array("Class.MetaSpec")[0]]
        meta_values = [x[0] for x in c.sia_array("Class.MetaValues")[0]]
        compose_onto, _, _ = c.sia("Class.ComposeOntoClassName")
    return {
        "name": name,
        "name_offset": name_off,
        "namespace": namespace,
        "namespace_offset": ns_off,
        "qualified": scope,
        "flags": flags,
        "offset": start,
        "end": c.pos,
        "properties": props,
        "methods": [x["qualified"] for x in methods],
        "method_table": method_table,
        "ref_regions": [("MethodTable", _mt_at, _mt_end), ("FactoryRefs", _fr_at, _br_at), ("BehaviorRefs", _br_at, _br_end)],
        "constructors": [x["qualified"] for x in ctors],
        "behaviors": [x["qualified"] for x in behaviors],
        "derived_from": derived_from,
        "shadow_type": shadow_type,
        "factory_ref_count": factory_n,
        "behavior_ref_count": behavior_refs_n,
        "in_preprocessor": in_preprocessor,
        "super_class": super_class,
        "code_super_class": code_super_class,
        "preprocessor_flags": class_flags,
        "config_name": config_name,
        "static_class_gv_name": static_class_gv_name,
        "placeable": placeable,
        "meta_spec": meta_spec,
        "meta_values": meta_values,
        "compose_onto_class_name": compose_onto,
    }


def read_global(c: Cursor, module: str, functions: list[dict[str, Any]]) -> dict[str, Any]:
    start = c.pos
    name, name_off, _ = c.sia("Global.Name")
    namespace, ns_off, _ = c.sia("Global.Namespace")
    ty = c.data_type("Global.Type")
    default_init, _ = c.bool4("Global.bIsDefaultInit")
    value = None
    init = None
    if not default_init:
        pure_const, _ = c.bool4("Global.bIsPureConstant")
        if pure_const:
            value, _ = c.i64("Global.PureConstantValue")
        else:
            has_init, _ = c.bool4("Global.bHasInitFunction")
            before = len(functions)
            fn = read_function(c, f"{module}.<glob:{name}>", "GlobalInitializer")
            functions.append(fn)
            if has_init:
                init = fn["qualified"]
            else:
                # Keep the serialized record for exact byte accounting, but mark it inactive.
                functions[before]["inactive_initializer"] = True
    return {
        "name": name,
        "name_offset": name_off,
        "namespace": namespace,
        "namespace_offset": ns_off,
        "offset": start,
        "end": c.pos,
        "type": ty,
        "is_default_init": default_init,
        "pure_constant_value": value,
        "init_function": init,
    }


def read_import(c: Cursor) -> dict[str, Any]:
    start = c.pos
    imported_from, from_off, _ = c.sia("Import.ImportedFromModule")
    name, name_off, _ = c.sia("Import.Name")
    namespace, ns_off, _ = c.sia("Import.Namespace")
    ptypes = [c.data_type("Import.ParameterTypes") for _ in range(c.count("Import.ParameterTypes", DATA_TYPE_SIZE)[0])]
    pflags, _, _ = c.i32_array("Import.ParameterFlags")
    defaults, _ = c.sia_array("Import.ParameterDefaultArgs")
    ret = c.data_type("Import.ReturnType")
    return {
        "offset": start,
        "end": c.pos,
        "imported_from": imported_from,
        "imported_from_offset": from_off,
        "name": name,
        "name_offset": name_off,
        "namespace": namespace,
        "namespace_offset": ns_off,
        "qualified": f"{imported_from}::{namespace + '::' if namespace else ''}{name}",
        "parameter_types": ptypes,
        "parameter_flags": pflags,
        "parameter_defaults": [x[0] for x in defaults],
        "return_type": ret,
    }


def read_module(c: Cursor, key: str, key_offset: int) -> dict[str, Any]:
    start = c.pos
    name, name_off, _ = c.sia("Module.Name")
    functions: list[dict[str, Any]] = []
    for _ in range(c.count("Module.Functions", MIN_FUNCTION_BYTES)[0]):
        functions.append(read_function(c, name, "FreeFunction"))
    classes = [read_class(c, name, functions) for _ in range(c.count("Module.Classes", MIN_CLASS_BYTES)[0])]
    enums: list[dict[str, Any]] = []
    for _ in range(c.count("Module.Enums", MIN_ENUM_BYTES)[0]):
        estart = c.pos
        ename, ename_off, _ = c.sia("Enum.Name")
        ens, ens_off, _ = c.sia("Enum.Namespace")
        names, _ = c.sia_array("Enum.Names")
        values, _, _ = c.i32_array("Enum.Values")
        enums.append(
            {
                "name": ename,
                "name_offset": ename_off,
                "namespace": ens,
                "namespace_offset": ens_off,
                "offset": estart,
                "end": c.pos,
                "entries": [x[0] for x in names],
                "values": values,
            }
        )
    globals_ = [read_global(c, name, functions) for _ in range(c.count("Module.GlobalVariables", MIN_GLOBAL_BYTES)[0])]
    imports = [read_import(c) for _ in range(c.count("Module.FunctionImports", MIN_IMPORT_BYTES)[0])]
    code_hash_pos = c.pos
    code_hash = c.data[code_hash_pos : code_hash_pos + 8]
    c.skip(8, "Module.CodeHash")
    imported_modules, _ = c.sia_array("Module.ImportedModules")
    statics_class_name, statics_off, _ = c.sia("Module.StaticsClassName")
    declared_events, _ = c.sia_array("Module.DeclaredEvents")
    declared_delegates, _ = c.sia_array("Module.DeclaredDelegates")
    file, file_off, _ = c.sia("Module.ScriptRelativeFilename")
    post_init, _ = c.sia_array("Module.PostInitFunctions")
    return {
        "tmap_key": key,
        "tmap_key_offset": key_offset,
        "module_offset": start,
        "module_end": c.pos,
        "record_offset": key_offset,
        "record_end": c.pos,
        "name": name,
        "name_offset": name_off,
        "file": file,
        "file_offset": file_off,
        "code_hash": code_hash.hex().upper(),
        "code_hash_offset": code_hash_pos,
        "functions": functions,
        "classes": classes,
        "enums": enums,
        "globals": globals_,
        "imports": imports,
        "imported_modules": [x[0] for x in imported_modules],
        "statics_class_name": statics_class_name,
        "declared_events": [x[0] for x in declared_events],
        "declared_delegates": [x[0] for x in declared_delegates],
        "post_init_functions": [x[0] for x in post_init],
    }


def read_type_reference(c: Cursor) -> dict[str, Any]:
    start = c.pos
    name, name_off, _ = c.sia("TypeRef.Name")
    module, module_off, _ = c.sia("TypeRef.Module")
    namespace, ns_off, _ = c.sia("TypeRef.Namespace")
    subtypes_n, subtypes_off, _ = c.fixed_array(DATA_TYPE_SIZE, "TypeRef.SubTypes")
    return {
        "offset": start,
        "end": c.pos,
        "name": name,
        "name_offset": name_off,
        "module": module,
        "module_offset": module_off,
        "namespace": namespace,
        "namespace_offset": ns_off,
        "subtype_count": subtypes_n,
        "subtypes_offset": subtypes_off,
    }


def read_function_reference(c: Cursor) -> dict[str, Any]:
    start = c.pos
    name, name_off, _ = c.sia("FuncRef.Name")
    module, module_off, _ = c.sia("FuncRef.Module")
    namespace, ns_off, _ = c.sia("FuncRef.Namespace")
    b0, _ = c.bool4("FuncRef.bIsConst")
    b1, _ = c.bool4("FuncRef.bIsImportedDecl")
    b2, _ = c.bool4("FuncRef.bIsMethod")
    object_type, _ = c.i64("FuncRef.ObjectType.OldReference")
    ptypes_n, _, _ = c.fixed_array(DATA_TYPE_SIZE, "FuncRef.ParameterTypes")
    ret = c.data_type("FuncRef.ReturnType")
    return {
        "offset": start,
        "end": c.pos,
        "name": name,
        "name_offset": name_off,
        "module": module,
        "module_offset": module_off,
        "namespace": namespace,
        "namespace_offset": ns_off,
        "is_const": b0,
        "is_imported_decl": b1,
        "is_method": b2,
        "object_type": object_type,
        "parameter_type_count": ptypes_n,
        "return_type": ret,
    }


def read_global_reference(c: Cursor) -> dict[str, Any]:
    start = c.pos
    name_raw, name_off, _ = c.sia_bytes("GlobalRef.Name")
    module, module_off, _ = c.sia("GlobalRef.Module")
    namespace, ns_off, _ = c.sia("GlobalRef.Namespace")
    is_string, _ = c.bool4("GlobalRef.bIsString")
    if is_string:
        try:
            name = name_raw.decode("utf-8")
        except UnicodeDecodeError as exc:
            raise ParseFailure(f"GlobalRef: invalid UTF-8 literal at {name_off:#x}") from exc
    else:
        name = name_raw.decode("cp1252", "replace")
    return {
        "offset": start,
        "end": c.pos,
        "name": name,
        "name_offset": name_off,
        "module": module,
        "module_offset": module_off,
        "namespace": namespace,
        "namespace_offset": ns_off,
        "is_string": is_string,
    }


def read_property_reference(c: Cursor) -> dict[str, Any]:
    start = c.pos
    name, name_off, _ = c.sia("PropertyRef.Name")
    old_type_id, _ = c.i32("PropertyRef.OldTypeId")
    return {
        "offset": start,
        "end": c.pos,
        "name": name,
        "name_offset": name_off,
        "old_type_id": old_type_id,
    }


def read_tail_table(c: Cursor, index: int) -> dict[str, Any]:
    name = TAIL_TABLE_NAMES[index]
    start = c.pos
    if index in (0, 2, 4, 6):
        n, count_off = c.count(name, 12)
        entries_start = c.pos
        rows: list[dict[str, Any]] = []
        for _ in range(n):
            row_start = c.pos
            key, _ = c.i64(name)
            if index == 0:
                value = read_type_reference(c)
            elif index == 2:
                value = read_function_reference(c)
            elif index == 4:
                value = read_global_reference(c)
            else:
                value = read_property_reference(c)
            rows.append({"key": key, "offset": row_start, "value": value})
        return {
            "index": index,
            "name": name,
            "offset": start,
            "count_offset": count_off,
            "entries_start": entries_start,
            "entries_end": c.pos,
            "count": n,
            "rows": rows,
        }
    if index in (1, 3):
        n, count_off = c.count(name, 12)
        entries_start = c.pos
        rows = []
        for _ in range(n):
            row_start = c.pos
            key, _ = c.i32(name)
            value, _ = c.i64(name)
            rows.append({"key": key, "value": value, "offset": row_start, "end": c.pos})
        return {
            "index": index,
            "name": name,
            "offset": start,
            "count_offset": count_off,
            "entries_start": entries_start,
            "entries_end": c.pos,
            "count": n,
            "rows": rows,
        }
    n, count_off = c.count(name, 4)
    entries_start = c.pos
    rows = []
    for _ in range(n):
        row_start = c.pos
        value, value_off, value_end = c.sia(name)
        rows.append({"value": value, "offset": row_start, "string_offset": value_off, "end": value_end})
    return {
        "index": index,
        "name": name,
        "offset": start,
        "count_offset": count_off,
        "entries_start": entries_start,
        "entries_end": c.pos,
        "count": n,
        "rows": rows,
    }


def parse_cache(data: bytes, label: str) -> dict[str, Any]:
    if len(data) < CACHE_HEADER_SIZE:
        raise ParseFailure(f"cache too short: {len(data)} bytes")
    guid = data[0:16].hex().upper()
    build_identifier = struct.unpack_from("<I", data, 0x10)[0]
    module_count = struct.unpack_from("<I", data, 0x14)[0]
    c = Cursor(data, CACHE_HEADER_SIZE, "Modules")
    if module_count * MIN_MODULE_ENTRY_BYTES > c.remaining():
        raise ParseFailure(
            f"Modules: count {module_count} needs at least "
            f"{module_count * MIN_MODULE_ENTRY_BYTES} bytes, have {c.remaining()}"
        )
    modules: list[dict[str, Any]] = []
    for _ in range(module_count):
        key, key_off, _ = c.fstring("Modules.TMapKey")
        modules.append(read_module(c, key, key_off))
    module_end = c.pos
    tail_start = c.pos
    tables = [read_tail_table(c, i) for i in range(N_TAIL_TABLES)]
    tail_end = c.pos
    if tail_end != len(data):
        raise ParseFailure(
            f"exact EOF failure: tail tables end at {tail_end:#x}, file length {len(data):#x}"
        )

    ref_maps = build_reference_maps(tables)
    for module in modules:
        for function in module["functions"]:
            function["resolved_references"] = resolve_function_references(function, ref_maps)

    strings: dict[str, list[dict[str, Any]]] = {}
    for m in modules:
        strings.setdefault("module_names", []).append(
            {"value": m["name"], "offset": m["name_offset"], "module": m["name"]}
        )
        strings.setdefault("module_files", []).append(
            {"value": m["file"], "offset": m["file_offset"], "module": m["name"]}
        )
        for f in m["functions"]:
            strings.setdefault("functions", []).append(
                {"value": f["qualified"], "offset": f["name_offset"], "module": m["name"]}
            )
        for cls in m["classes"]:
            strings.setdefault("classes", []).append(
                {"value": cls["qualified"], "offset": cls["name_offset"], "module": m["name"]}
            )
            if cls["super_class"]:
                strings.setdefault("class_base_refs", []).append(
                    {"value": cls["super_class"], "offset": cls["offset"], "module": m["name"]}
                )
        for g in m["globals"]:
            strings.setdefault("globals", []).append(
                {"value": f"{m['name']}.{g['namespace'] + '::' if g['namespace'] else ''}{g['name']}", "offset": g["name_offset"], "module": m["name"]}
            )
        for imp in m["imports"]:
            strings.setdefault("imports", []).append(
                {"value": imp["qualified"], "offset": imp["name_offset"], "module": m["name"]}
            )
    for t in tables:
        for row in t["rows"]:
            if t["index"] in (0, 2):
                v = row["value"]
                strings.setdefault(f"tail_{t['name']}", []).append(
                    {"value": v["name"], "offset": v["name_offset"], "module": v["module"]}
                )
            elif t["index"] == 4:
                v = row["value"]
                strings.setdefault("tail_GlobalReferences", []).append(
                    {"value": v["name"], "offset": v["name_offset"], "module": v["module"]}
                )
            elif t["index"] == 6:
                v = row["value"]
                strings.setdefault("tail_PropertyReferences", []).append(
                    {"value": v["name"], "offset": v["name_offset"], "module": ""}
                )
            elif t["index"] == 5:
                strings.setdefault("tail_StaticNames", []).append(
                    {"value": row["value"], "offset": row["string_offset"], "module": ""}
                )

    interest_hits: dict[str, list[dict[str, Any]]] = {}
    for term in INTEREST_TERMS:
        hits: list[dict[str, Any]] = []
        needle = term.encode("ascii")
        pos = data.find(needle)
        while pos != -1:
            hits.append({"offset": pos, "context": data[max(0, pos - 32) : pos + len(needle) + 32].decode("cp1252", "replace")})
            pos = data.find(needle, pos + 1)
        if hits:
            interest_hits[term] = hits

    all_functions = [f for m in modules for f in m["functions"]]
    all_refs = [r for f in all_functions for r in f["resolved_references"]]
    counts = {
        "modules": len(modules),
        "functions": len(all_functions),
        "classes": sum(len(m["classes"]) for m in modules),
        "enums": sum(len(m["enums"]) for m in modules),
        "globals": sum(len(m["globals"]) for m in modules),
        "imports": sum(len(m["imports"]) for m in modules),
        "bytecode_dwords": sum(f["bytecode_dwords"] for f in all_functions),
        "resolved_references": len(all_refs),
        "resolved_function_id_calls": sum(r["kind"] == "function_id" for r in all_refs),
        "resolved_function_pointer_calls": sum(r["kind"] == "function_pointer" for r in all_refs),
        "resolved_global_pointers": sum(r["kind"] == "global_pointer" for r in all_refs),
        "resolved_type_ids": sum(r["kind"] == "type_id" for r in all_refs),
        "resolved_type_pointers": sum(r["kind"] == "type_pointer" for r in all_refs),
        "resolved_static_names": sum(r["kind"] == "static_name" for r in all_refs),
        "resolved_member_operands": sum(r["kind"] == "member" for r in all_refs),
        "decoded_instructions": sum(f.get("disassembly_instruction_count", 0) for f in all_functions),
        "call_instructions": sum(f.get("call_instruction_count", 0) for f in all_functions),
        "unresolved_call_operands": sum(f.get("unresolved_call_operand_count", 0) for f in all_functions),
    }
    return {
        "tool": "read_only_cache_inspector.py",
        "label": label,
        "writes_performed": False,
        "evidence_kind": "static_gore_shaped_byte_walk_not_rea_runtime_evidence",
        "parse_result": "exact_eof",
        "header": {
            "guid16": guid,
            "build_identifier": build_identifier,
            "module_count": module_count,
            "header_offset": 0,
            "header_end": CACHE_HEADER_SIZE,
            "gore_magic_note": "VHOLUME build_identifier is 4; GORE qualified magic 0x9e377abe was not required.",
        },
        "regions": {
            "modules_start": CACHE_HEADER_SIZE,
            "modules_end": module_end,
            "tail_tables_start": tail_start,
            "tail_tables_end": tail_end,
        },
        "counts": counts,
        "modules": modules,
        "tail_tables": [
            {k: v for k, v in t.items() if k != "rows"} | {"row_preview": t["rows"][:8]}
            for t in tables
        ],
        "strings": strings,
        "interest_literal_hits": interest_hits,
    }


def module_summary(modules: list[dict[str, Any]]) -> list[dict[str, Any]]:
    return [
        {
            "key": m["tmap_key"],
            "name": m["name"],
            "file": m["file"],
            "record_offset": m["record_offset"],
            "record_end": m["record_end"],
            "code_hash": m["code_hash"],
            "functions": len(m["functions"]),
            "classes": len(m["classes"]),
            "enums": len(m["enums"]),
            "globals": len(m["globals"]),
            "imports": len(m["imports"]),
            "bytecode_dwords": sum(f["bytecode_dwords"] for f in m["functions"]),
            "class_names": [c["qualified"] for c in m["classes"]],
            "function_names": [f["qualified"] for f in m["functions"]],
        }
        for m in modules
    ]


def names_by_module(modules: list[dict[str, Any]], kind: str) -> dict[str, set[str]]:
    out: dict[str, set[str]] = {}
    for m in modules:
        if kind == "module":
            vals = [m["name"]]
        elif kind == "file":
            vals = [m["file"]]
        elif kind == "class":
            vals = [c["qualified"] for c in m["classes"]]
        elif kind == "function":
            vals = [f["qualified"] for f in m["functions"]]
        elif kind == "import":
            vals = [i["qualified"] for i in m["imports"]]
        elif kind == "global":
            vals = [f"{m['name']}.{g['name']}" for g in m["globals"]]
        else:
            raise ParseFailure(f"unknown diff kind {kind}")
        out[m["name"]] = set(vals)
    return out


def set_delta(a: dict[str, set[str]], b: dict[str, set[str]]) -> dict[str, Any]:
    keys = sorted(set(a) | set(b))
    rows = []
    for key in keys:
        av = a.get(key, set())
        bv = b.get(key, set())
        if av != bv:
            rows.append(
                {
                    "module": key,
                    "added": sorted(bv - av),
                    "removed": sorted(av - bv),
                }
            )
    return {"changed_modules": rows, "added_modules": sorted(set(b) - set(a)), "removed_modules": sorted(set(a) - set(b))}


def diff_caches(clean: dict[str, Any], v041: dict[str, Any], v09: dict[str, Any]) -> dict[str, Any]:
    result: dict[str, Any] = {
        "tool": "read_only_cache_inspector.py",
        "writes_performed": False,
        "evidence_kind": "static_gore_shaped_byte_walk_not_rea_runtime_evidence",
        "identities": {
            "clean": clean["identity"],
            "v041": v041["identity"],
            "v09": v09["identity"],
        },
    }
    for label, parsed in (("clean", clean), ("v041", v041), ("v09", v09)):
        result[f"{label}_summary"] = {
            "header": parsed["result"]["header"],
            "regions": parsed["result"]["regions"],
            "counts": parsed["result"]["counts"],
            "tail_counts": [t["count"] for t in parsed["result"]["tail_tables"]],
        }
        result[f"{label}_modules"] = module_summary(parsed["result"]["modules"])

    m41 = names_by_module(clean["result"]["modules"], "module")
    m09 = names_by_module(v041["result"]["modules"], "module")
    result["module_names_clean_to_041"] = set_delta(m41, names_by_module(v041["result"]["modules"], "module"))
    result["module_names_041_to_09"] = set_delta(m09, names_by_module(v09["result"]["modules"], "module"))
    for kind in ("class", "function", "import", "global", "file"):
        result[f"{kind}_clean_to_041"] = set_delta(
            names_by_module(clean["result"]["modules"], kind),
            names_by_module(v041["result"]["modules"], kind),
        )
        result[f"{kind}_041_to_09"] = set_delta(
            names_by_module(v041["result"]["modules"], kind),
            names_by_module(v09["result"]["modules"], kind),
        )

    offsets: dict[str, dict[str, dict[str, int]]] = {}
    for label, parsed in (("clean", clean), ("v041", v041), ("v09", v09)):
        offsets[label] = {
            m["name"]: {"start": m["record_offset"], "end": m["record_end"], "code_hash": m["code_hash"]}
            for m in parsed["result"]["modules"]
        }
    relocation = []
    for name in sorted(set(offsets["clean"]) | set(offsets["v041"]) | set(offsets["v09"])):
        a = offsets["clean"].get(name)
        b = offsets["v041"].get(name)
        d = offsets["v09"].get(name)
        if a and b and d:
            relocation.append(
                {
                    "module": name,
                    "clean_start": a["start"],
                    "v041_start": b["start"],
                    "v09_start": d["start"],
                    "clean_hash": a["code_hash"],
                    "v041_hash": b["code_hash"],
                    "v09_hash": d["code_hash"],
                    "clean_to_041_shift": b["start"] - a["start"],
                    "041_to_09_shift": d["start"] - b["start"],
                    "hash_clean_041": a["code_hash"] == b["code_hash"],
                    "hash_041_09": b["code_hash"] == d["code_hash"],
                }
            )
    result["module_relocation_and_hash"] = relocation
    return result


def parse_irpatch1(patch: bytes, source: Optional[bytes] = None) -> dict[str, Any]:
    if len(patch) < PATCH_HEADER_SIZE or patch[:8] != PATCH_MAGIC:
        raise ParseFailure("bad IRPATCH1 header")
    source_hash = patch[8:40].hex().upper()
    target_hash = patch[40:72].hex().upper()
    target_len = struct.unpack_from("<q", patch, 72)[0]
    op_count = struct.unpack_from("<i", patch, 80)[0]
    if target_len < 0 or op_count < 0:
        raise ParseFailure("negative IRPATCH1 target length or operation count")
    pos = PATCH_HEADER_SIZE
    out = bytearray()
    runs: list[dict[str, Any]] = []
    copy_ops = insert_ops = 0
    copied = inserted = 0
    for i in range(op_count):
        if pos >= len(patch):
            raise ParseFailure(f"IRPATCH1 operation {i} starts past end")
        kind = patch[pos]
        pos += 1
        if kind == 0:
            if pos + 8 > len(patch):
                raise ParseFailure(f"IRPATCH1 truncated copy operation {i}")
            off, length = struct.unpack_from("<ii", patch, pos)
            pos += 8
            if off < 0 or length < 0 or off + length > (len(source) if source is not None else off + length):
                raise ParseFailure(f"IRPATCH1 invalid copy bounds in operation {i}")
            chunk = bytes(source[off : off + length]) if source is not None else b""
            out_start = len(out)
            out.extend(chunk)
            copy_ops += 1
            copied += length
            run = {
                "kind": "copy",
                "out_start": out_start,
                "out_end": len(out),
                "source_ranges": [{"start": off, "end": off + length, "delta": out_start - off}],
            }
        elif kind == 1:
            if pos + 4 > len(patch):
                raise ParseFailure(f"IRPATCH1 truncated insert operation {i}")
            length = struct.unpack_from("<i", patch, pos)[0]
            pos += 4
            if length < 0 or pos + length > len(patch):
                raise ParseFailure(f"IRPATCH1 invalid insert bounds in operation {i}")
            chunk = patch[pos : pos + length]
            pos += length
            out_start = len(out)
            out.extend(chunk)
            insert_ops += 1
            inserted += length
            run = {"kind": "insert", "out_start": out_start, "out_end": len(out), "length": length}
        else:
            raise ParseFailure(f"IRPATCH1 unknown operation kind {kind} in operation {i}")
        if runs and runs[-1]["kind"] == run["kind"] and runs[-1]["out_end"] == run["out_start"]:
            prev = runs[-1]
            prev["out_end"] = run["out_end"]
            prev["ops"] = prev.get("ops", 1) + 1
            if run["kind"] == "copy":
                prev["source_ranges"].extend(run["source_ranges"])
            else:
                prev["length"] = prev["out_end"] - prev["out_start"]
        else:
            runs.append(run | {"ops": 1})
    if pos != len(patch):
        raise ParseFailure(f"IRPATCH1 stream ended at {pos}, patch length {len(patch)}")
    if len(out) != target_len:
        raise ParseFailure(f"IRPATCH1 reconstructed length {len(out)} != declared {target_len}")
    actual_target = digest_bytes(bytes(out))
    if actual_target != target_hash:
        raise ParseFailure(f"IRPATCH1 reconstructed hash mismatch: {actual_target} != {target_hash}")
    if source is not None and digest_bytes(source) != source_hash:
        raise ParseFailure("IRPATCH1 source hash mismatch")
    return {
        "source_sha256": source_hash,
        "target_sha256": target_hash,
        "target_length": target_len,
        "operation_count": op_count,
        "copy_operations": copy_ops,
        "insert_operations": insert_ops,
        "copied_bytes": copied,
        "inserted_bytes": inserted,
        "run_count": len(runs),
        "runs": runs,
        "reconstructed_sha256": actual_target,
        "reconstructed_length": len(out),
    }


def patch_map(zip_path: pathlib.Path, source_path: pathlib.Path, target_path: Optional[pathlib.Path]) -> dict[str, Any]:
    refuse_game_path(zip_path, "input read")
    refuse_game_path(source_path, "input read")
    source, source_identity = read_all(source_path)
    with zipfile.ZipFile(zip_path, "r") as z:
        names = [n for n in z.namelist() if n.lower().endswith(".patch")]
        if len(names) != 1:
            raise ParseFailure(f"expected one patch member, found {len(names)}")
        patch = z.read(names[0])
    parsed = parse_irpatch1(patch, source)
    result = {
        "tool": "read_only_cache_inspector.py",
        "writes_performed": False,
        "zip": {"path": str(zip_path), "bytes": zip_path.stat().st_size, "sha256": hash_file(zip_path)},
        "patch_member": names[0],
        "patch": {"bytes": len(patch), "sha256": digest_bytes(patch)},
        "source": source_identity,
        "parsed": parsed,
    }
    if target_path is not None:
        target, target_identity = read_all(target_path)
        result["target"] = target_identity
        result["target_matches_declared"] = target_identity["sha256"] == parsed["target_sha256"]
    return result


def write_output(result: dict[str, Any], output: Optional[pathlib.Path]) -> dict[str, Any]:
    if output is None:
        return result
    refuse_game_path(output, "output write")
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result, indent=2), encoding="utf-8")
    return {**result, "output_written": str(output)}


CSV_FIELDS = [
    "label", "scope", "kind", "module", "name", "value", "offset", "offset_end",
    "length", "sha256", "count", "bytecode_dwords", "bytecode_sha256",
    "resolved_refs", "notes",
]


def build_csv_rows(result: dict[str, Any]) -> list[dict[str, Any]]:
    parsed = result["result"]
    identity = result["identity"]
    label = parsed["label"]
    rows: list[dict[str, Any]] = []

    def add(**kwargs: Any) -> None:
        row = {field: "" for field in CSV_FIELDS}
        row["label"] = label
        row.update(kwargs)
        rows.append(row)

    add(
        scope="cache", kind="identity", name=label, value=identity["path"],
        length=identity["bytes"], sha256=identity["sha256"],
        notes="exact bytes and hash observed read-only",
    )
    for key, value in parsed["header"].items():
        add(scope="header", kind=key, value=str(value))
    for key, value in parsed["regions"].items():
        add(scope="region", kind=key, value=str(value))
    for key, value in parsed["counts"].items():
        add(scope="cache", kind="count", name=key, value=str(value))
    for t in parsed["tail_tables"]:
        add(
            scope="tail_table", kind=t["name"], offset=t["offset"],
            offset_end=t["entries_end"], count=t["count"],
            notes=f"count_offset={t['count_offset']:#x}; entries_start={t['entries_start']:#x}",
        )
    for m in parsed["modules"]:
        add(
            scope="module", kind="module", module=m["name"], name=m["name"],
            value=m["tmap_key"], offset=m["record_offset"], offset_end=m["record_end"],
            length=m["record_end"] - m["record_offset"], sha256=m["code_hash"],
            notes=f"file={m['file']}; functions={len(m['functions'])}; classes={len(m['classes'])}; globals={len(m['globals'])}",
        )
        for cls in m["classes"]:
            add(
                scope="class", kind="class", module=m["name"], name=cls["qualified"],
                value=cls["super_class"] or "", offset=cls["offset"], offset_end=cls["end"],
                length=cls["end"] - cls["offset"],
                notes=f"code_super={cls['code_super_class'] or ''}; properties={len(cls['properties'])}",
            )
            for prop in cls["properties"]:
                add(
                    scope="property", kind="property", module=m["name"], name=prop["name"],
                    offset=prop["offset"], offset_end=prop["end"],
                    notes=f"token={prop['type']['token']}; type_info={prop['type']['type_info']}; uproperty={prop['is_uproperty']}",
                )
        for f in m["functions"]:
            refs = "; ".join(
                f"{r['kind']}:{r.get('name') or r.get('property_name') or ''}"
                for r in f["resolved_references"]
            )
            add(
                scope="function", kind=f["kind"], module=m["name"], name=f["qualified"],
                offset=f["record_offset"], offset_end=f["record_end"],
                length=f["record_end"] - f["record_offset"],
                bytecode_dwords=f["bytecode_dwords"], bytecode_sha256=f["bytecode_sha256"],
                resolved_refs=refs,
                notes=f"bytecode={f['bytecode_offset']:#x}..{f['bytecode_end']:#x}; id={f['id']}; ufunction={f['is_ufunction']}",
            )
        for g in m["globals"]:
            add(
                scope="global", kind="global", module=m["name"],
                name=f"{g['namespace']}::{g['name']}" if g["namespace"] else g["name"],
                offset=g["offset"], offset_end=g["end"], length=g["end"] - g["offset"],
                notes=f"default_init={g['is_default_init']}; pure={g['pure_constant_value']}; init={g['init_function'] or ''}",
            )
        for enum in m["enums"]:
            add(
                scope="enum", kind="enum", module=m["name"], name=enum["name"],
                offset=enum["offset"], offset_end=enum["end"], count=len(enum["entries"]),
            )
        for imp in m["imports"]:
            add(
                scope="import", kind="import", module=m["name"], name=imp["qualified"],
                offset=imp["offset"], offset_end=imp["end"],
            )
    for term, hits in parsed["interest_literal_hits"].items():
        for hit in hits:
            add(scope="literal", kind="interest", name=term, value=hit["context"], offset=hit["offset"])
    return rows


def write_csv(result: dict[str, Any], output: pathlib.Path) -> dict[str, Any]:
    refuse_game_path(output, "output write")
    output.parent.mkdir(parents=True, exist_ok=True)
    rows = build_csv_rows(result)
    with output.open("w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=CSV_FIELDS)
        writer.writeheader()
        writer.writerows(rows)
    return {**result, "output_written": str(output), "csv_rows": len(rows)}


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest="command", required=True)
    i = sub.add_parser("inspect")
    i.add_argument("--cache", required=True, type=pathlib.Path)
    i.add_argument("--label")
    i.add_argument("--output", type=pathlib.Path)
    c = sub.add_parser("csv")
    c.add_argument("--cache", required=True, type=pathlib.Path)
    c.add_argument("--label")
    c.add_argument("--output", required=True, type=pathlib.Path)
    d = sub.add_parser("diff")
    d.add_argument("--clean", required=True, type=pathlib.Path)
    d.add_argument("--v041", required=True, type=pathlib.Path)
    d.add_argument("--v09", required=True, type=pathlib.Path)
    d.add_argument("--output", type=pathlib.Path)
    m = sub.add_parser("patch-map")
    m.add_argument("--zip", required=True, type=pathlib.Path)
    m.add_argument("--source-cache", required=True, type=pathlib.Path)
    m.add_argument("--target-cache", type=pathlib.Path)
    m.add_argument("--output", type=pathlib.Path)
    sub.add_parser("selftest")
    return p


def main(argv: Optional[list[str]] = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        if args.command == "inspect":
            data, identity = read_all(args.cache)
            result = {
                "tool": "read_only_cache_inspector.py",
                "identity": identity,
                "result": parse_cache(data, args.label or args.cache.name),
            }
            result = write_output(result, args.output)
        elif args.command == "csv":
            data, identity = read_all(args.cache)
            result = {
                "tool": "read_only_cache_inspector.py",
                "identity": identity,
                "result": parse_cache(data, args.label or args.cache.name),
            }
            written = write_csv(result, args.output)
            result = {"output_written": written["output_written"], "csv_rows": written["csv_rows"]}
        elif args.command == "diff":
            sources = {}
            for label, path in (("clean", args.clean), ("v041", args.v041), ("v09", args.v09)):
                data, identity = read_all(path)
                sources[label] = {
                    "identity": identity,
                    "result": parse_cache(data, label),
                }
            result = write_output(diff_caches(sources["clean"], sources["v041"], sources["v09"]), args.output)
        elif args.command == "patch-map":
            result = write_output(patch_map(args.zip, args.source_cache, args.target_cache), args.output)
        else:
            here = pathlib.Path(__file__).resolve().parent
            if str(here) not in sys.path:
                sys.path.insert(0, str(here))
            import test_read_only_cache_inspector

            suite = __import__("unittest").defaultTestLoader.loadTestsFromModule(test_read_only_cache_inspector)
            ok = __import__("unittest").TextTestRunner(verbosity=2).run(suite).wasSuccessful()
            return 0 if ok else 1
        print(json.dumps(result, indent=2))
        return 0
    except ParseFailure as exc:
        print(json.dumps({"parse_failure": str(exc)}, indent=2), file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
