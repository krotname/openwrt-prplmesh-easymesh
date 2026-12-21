#!/usr/bin/env python3
"""Exercise standalone wired discovery on a private veth pair, with no LAN access."""
import collections
import pathlib
import socket
import struct
import sys
import time

BRIDGE = bytes.fromhex("021100000001")
CLIENTS = (bytes.fromhex("021100000002"), bytes.fromhex("021100000003"))
MULTICAST = bytes.fromhex("0180c2000013")
EOM = bytes(3)
PROFILE = 0xB3


def check(ok, message):
    if not ok:
        raise RuntimeError(message)


def private_port():
    uid = pathlib.Path("/proc/self/uid_map").read_text().split()
    check(len(uid) == 3 and uid[0] == "0" and int(uid[1]) > 0 and uid[2] == "1",
          "use a rootless user namespace")
    check(sorted(n for _, n in socket.if_nameindex()) == ["br-lan", "eth1", "lo", "pm-peer"],
          "unexpected interfaces")
    net = pathlib.Path("/sys/class/net")
    for name, addr in [("pm-peer", CLIENTS[0]), ("eth1", BRIDGE), ("br-lan", BRIDGE)]:
        check((net / name / "address").read_text().strip() == addr.hex(":"), "wrong fixture")
        check(not (net / name / "device").exists(), "physical device")
    for a, b in [("eth1", "pm-peer"), ("pm-peer", "eth1")]:
        check(int((net / a / "iflink").read_text()) == socket.if_nametoindex(b), "wrong peer")
    sock = socket.socket(socket.AF_PACKET, socket.SOCK_RAW, socket.htons(0x893A))
    sock.bind(("pm-peer", 0))
    return sock


def tlv(kind, value):
    return struct.pack("!BH", kind, len(value)) + value


def parse_tlvs(data):
    fields = []
    while len(data) >= 3:
        kind, size = struct.unpack_from("!BH", data)
        check(len(data) >= size + 3, "truncated TLV")
        if kind == 0:
            check(size == 0, "invalid EOM")
            return fields
        fields.append((kind, data[3:3 + size]))
        data = data[3 + size:]
    raise ValueError("no EOM")


def packet(dst, src, kind, mid, data=b""):
    flags = 0xC0 if kind == 7 else 0x80
    header = struct.pack("!HBBHHBB", 0x893A, 0, 0, kind, mid, 0, flags)
    return (dst + src + header + data + EOM).ljust(60, b"\0")


def query(index, kind, mid, destination=None):
    src = CLIENTS[index % 2]
    data = b""
    if kind == 7:
        data = (tlv(1, src) + tlv(13, b"\0") + tlv(14, bytes([(index // 2) % 2])) +
                tlv(128, b"\x01\x01") + tlv(129, b"\x01\x00"))
    if index % 2:
        data += tlv(PROFILE, b"\x02")
    return packet(destination or (MULTICAST if kind == 7 else BRIDGE), src, kind, mid, data)


def receive(sock, wait):
    end = time.monotonic() + wait
    while time.monotonic() < end:
        sock.settimeout(max(0.001, end - time.monotonic()))
        try:
            data = sock.recv(4096)
        except socket.timeout:
            break
        if len(data) >= 22 and data[6:12] == BRIDGE:
            typ, mid = struct.unpack_from("!HH", data, 16)
            yield typ, mid, data[:6], parse_tlvs(data[22:])


def validate(typ, dst, fields, index):
    check(dst == CLIENTS[index % 2], "wrong destination")
    tlvs = dict(fields)
    check(len(fields) == len(tlvs), "duplicate TLV")
    check(tlvs.get(128) == b"\x01\0", "service is not controller only")
    check(tlvs.get(PROFILE) == (b"\x01" if index % 2 else None), "profile mismatch")
    if typ == 8:
        check(tlvs.get(15) == b"\0" and tlvs.get(16) == bytes([(index // 2) % 2]),
              "role or band mismatch")
    else:
        check(set(tlvs) <= {3, 128, PROFILE}, "unexpected topology data")
        dev = tlvs[3]
        check(len(dev) == 16 and dev[:13] == BRIDGE + b"\1" + BRIDGE, "wrong AL/interface")
        check(dev[-1] == 0 and dev[13:15] in (b"\0\0", b"\0\1", b"\xff\xff"), "invalid medium")
        return dev[13:15].hex()


def exercise(sock, count, baseline=False):
    medium = set()
    for kind, start in [(7, 1200), (2, 9000)]:
        got = collections.Counter()
        for i in range(count):
            sock.send(query(i, kind, start + i))
            time.sleep(0.007)
            if (i + 1) % 20 == 0 or i + 1 == count:
                for typ, mid, dst, fields in receive(sock, 0.25 if i + 1 < count else 1):
                    if typ != kind + 1:
                        continue
                    check(start <= mid < start + count, "wrong message identifier")
                    mode = validate(typ, dst, fields, mid - start)
                    if mode:
                        medium.add(mode)
                    got[mid] += 1
        expected = 0 if baseline and kind == 2 else count
        print("kind", kind, "sent", count, "replies", sum(got.values()), "matched", len(got),
              "medium", sorted(medium), flush=True)
        check(len(got) == expected and sum(got.values()) == expected, "missing or duplicate reply")
    for i, dst in enumerate((MULTICAST, CLIENTS[1])):
        sock.send(query(0, 2, 41000 + i, dst))
    check(not any(t == 3 for t, *_ in receive(sock, 0.6)), "answered non-directed query")
    print("unrelated queries ignored")


def self_test():
    for i in range(4):
        profile = tlv(PROFILE, b"\1") if i % 2 else b""
        service = tlv(128, b"\1\0")
        info = tlv(3, BRIDGE + b"\1" + BRIDGE + b"\0\1\0")
        fields = parse_tlvs(info + service + profile + EOM)
        check(validate(3, CLIENTS[i % 2], fields, i) == "0001", "valid fixture")
        for bad in (info, info + service * 2 + profile, service + profile,
                    info + tlv(128, b"\1\1") + profile):
            try:
                validate(3, CLIENTS[i % 2], parse_tlvs(bad + EOM), i)
            except (RuntimeError, KeyError):
                continue
            raise ValueError("accepted invalid fixture")
    print("wired response parser passed")


if __name__ == "__main__":
    if sys.argv[1:] == ["--self-test"]:
        self_test()
    else:
        count = int(sys.argv[1])
        check(0 < count <= 1024, "count must be in 1..1024")
        with private_port() as port:
            exercise(port, count, "--baseline" in sys.argv)
