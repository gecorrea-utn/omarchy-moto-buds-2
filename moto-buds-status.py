#!/usr/bin/python3
import json
import socket
import struct
import sys
import subprocess
import time
import zlib

ADDRESS = ""


def discover_address():
    if len(sys.argv) > 2 and sys.argv[2] != "" and ":" in sys.argv[2]:
        return sys.argv[2]
    try:
        output = subprocess.check_output(
            ["bluetoothctl", "devices"], text=True, timeout=2
        )
    except (OSError, subprocess.SubprocessError):
        return ""
    for line in output.splitlines():
        parts = line.strip().split(" ", 2)
        if len(parts) == 3 and "moto buds" in parts[2].lower():
            return parts[1]
    return ""


ADDRESS = discover_address()


def level(value):
    if value == 0xFF:
        return None, False
    return min(value & 0x7F, 100), bool(value & 0x80)


def frame(opcode, seq=0, payload=b""):
    header = struct.pack("<H", opcode)[::-1] + b"\x80\x00"
    header += struct.pack("<H", len(payload))
    header += struct.pack("<H", seq)
    body = header + payload
    envelope = b"HEAD" + struct.pack("<H", len(body)) + body
    return envelope + struct.pack("<I", zlib.crc32(envelope)) + b"TAIL"


def battery_reply(data):
    start = 0
    while True:
        start = data.find(b"HEAD", start)
        if start < 0:
            return None
        if len(data) < start + 14:
            return None
        length = struct.unpack("<H", data[start + 4:start + 6])[0]
        end = start + 6 + length + 8
        if len(data) < end:
            start += 1
            continue
        body = data[start + 6:start + 6 + length]
        crc_expected = struct.unpack("<I", data[start + 6 + length:start + 10 + length])[0]
        crc_actual = zlib.crc32(data[start:start + 6 + length])
        if data[start + 10 + length:end] == b"TAIL" and crc_expected == crc_actual:
            if len(body) >= 11:
                opcode = struct.unpack(">H", body[0:2])[0]
                payload_length = struct.unpack("<H", body[4:6])[0]
                payload = body[8:]
                if opcode in (5, 9) and len(payload) >= 3:
                    left, left_charging = level(payload[0])
                    right, right_charging = level(payload[1])
                    case, case_charging = level(payload[2])
                    return {
                        "left": left,
                        "right": right,
                        "case": case,
                        "leftCharging": left_charging,
                        "rightCharging": right_charging,
                        "caseCharging": case_charging,
                    }
        start += 1


def query(address):
    request = frame(5)
    channels = [28] + [channel for channel in range(1, 31) if channel != 28]
    for channel in channels:
        sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM)
        sock.settimeout(0.35)
        try:
            sock.connect((address, channel))
            sock.sendall(request)
            data = b""
            deadline = time.monotonic() + 1.2
            while time.monotonic() < deadline:
                sock.settimeout(max(0.05, deadline - time.monotonic()))
                try:
                    chunk = sock.recv(4096)
                except socket.timeout:
                    break
                if not chunk:
                    break
                data += chunk
                result = battery_reply(data)
                if result:
                    return result
        except OSError:
            pass
        finally:
            sock.close()
    return None


def set_payload(address, opcode, payload):
    request = frame(opcode, 0, payload)
    channels = [28] + [channel for channel in range(1, 31) if channel != 28]
    for channel in channels:
        sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM)
        sock.settimeout(0.35)
        try:
            sock.connect((address, channel))
            sock.sendall(request)
            return {"sent": True, "opcode": opcode}
        except OSError:
            pass
        finally:
            sock.close()
    return {"sent": False, "opcode": opcode}


def read_payload(address, opcode):
    request = frame(opcode)
    channels = [28] + [channel for channel in range(1, 31) if channel != 28]
    for channel in channels:
        sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM)
        sock.settimeout(0.45)
        try:
            sock.connect((address, channel))
            sock.sendall(request)
            sock.settimeout(0.8)
            data = b""
            deadline = time.monotonic() + 0.9
            while time.monotonic() < deadline:
                try:
                    chunk = sock.recv(4096)
                except socket.timeout:
                    break
                if not chunk:
                    break
                data += chunk
                cursor = data.find(b"HEAD")
                if cursor >= 0 and len(data) >= cursor + 14:
                    envelope_length = struct.unpack("<H", data[cursor + 4:cursor + 6])[0]
                    end = cursor + 6 + envelope_length + 8
                    if len(data) >= end:
                        body = data[cursor + 6:end - 8]
                        if len(body) >= 8:
                            response_opcode = struct.unpack(">H", body[0:2])[0]
                            payload_length = struct.unpack("<H", body[4:6])[0]
                            payload = body[8:]
                            if response_opcode == opcode:
                                return payload[:payload_length] if payload_length else b""
            sock.close()
        except OSError:
            pass
        finally:
            try:
                sock.close()
            except Exception:
                pass
    return b""


if len(sys.argv) > 1:
    action = sys.argv[1]
    if action == "anc":
        mode = sys.argv[2] if len(sys.argv) > 2 else "off"
        pairs = {
            "off": (0, 0),
            "adaptive": (1, 1),
            "noise": (1, 3),
            "transparency": (2, 0),
        }
        pair = pairs.get(mode)
        print(json.dumps(set_payload(ADDRESS, 513, bytes(pair)) if pair else {"sent": False}))
    elif action == "eq":
        try:
            preset = max(1, min(63, int(sys.argv[2])))
            print(json.dumps(set_payload(ADDRESS, 771, bytes([preset]))))
        except (IndexError, ValueError):
            print(json.dumps({"sent": False}))
    elif action == "hires":
        print(json.dumps(set_payload(ADDRESS, 781, bytes([1 if sys.argv[2] == "on" else 0]))))
    elif action == "lowlatency":
        print(json.dumps(set_payload(ADDRESS, 783, bytes([1 if sys.argv[2] == "on" else 0]))))
    elif action == "inear":
        print(json.dumps(set_payload(ADDRESS, 1027, bytes([1 if sys.argv[2] == "on" else 0]))))
    elif action == "ring":
        side = sys.argv[2] if len(sys.argv) > 2 else "both"
        payload = {"left": b"\x01\x00", "right": b"\x00\x01", "both": b"\x01\x01", "stop": b"\x00\x00"}[side]
        print(json.dumps(set_payload(ADDRESS, 1029, payload)))
    elif action == "status":
        anc = read_payload(ADDRESS, 512)
        time.sleep(0.15)
        eq = read_payload(ADDRESS, 770)
        anc_mode = "unknown"
        if len(anc) >= 2:
            mode, anc_type = anc[0], anc[1]
            if mode == 0:
                anc_mode = "off"
            elif mode == 1:
                anc_mode = "adaptive" if anc_type == 1 else "noise"
            elif mode == 2:
                anc_mode = "transparency"
        preset = eq[0] if eq else None
        print(json.dumps({"ancMode": anc_mode, "eqPreset": preset}))
    else:
        print(json.dumps({"sent": False}))
else:
    result = query(ADDRESS)
    print(json.dumps(result if result else {}))
