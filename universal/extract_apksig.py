#!/usr/bin/env python3
"""Extract APK v2 signing certificate size + SHA256, matching KernelSU apk_sign.c.

KernelSU manager check parses the v2 block: signers -> first signer ->
signed_data -> certificates (length-prefixed) -> u32 cert_size + DER bytes,
then sha256(cert DER) hex. We scan the signing block for the v2 pair id
and parse from there, which is robust to block-size arithmetic differences.
"""
import sys, struct, hashlib, zipfile, re

def u32(b, o): return struct.unpack_from('<I', b, o)[0]
def u64(b, o): return struct.unpack_from('<Q', b, o)[0]

def lp_end(b, o, end):
    n = u32(b, o)
    if n > end - o - 4: raise ValueError('bad len prefix')
    return o + 4 + n

def find_v2(data, start, end):
    """find v2 pair id 0x7109871a; return offset of its value (after id)"""
    pat = struct.pack('<I', 0x7109871a)
    i = data.find(pat, start, end)
    if i < 0: raise ValueError('no v2 pair id')
    return i + 4

def parse(data):
    eocd = data.rfind(b'PK\x05\x06')
    cd_off = u32(data, eocd + 16)
    magic = data[cd_off-16:cd_off]
    if magic != b'APK Sig Block 42': raise ValueError('no sig magic')
    # signing block spans from (cd_off - 24 - sb_size) to cd_off-16
    sb_size = u64(data, cd_off-24)
    blk_start = cd_off - 24 - sb_size
    blk_end = cd_off - 16
    v = find_v2(data, blk_start, blk_end)   # -> signers sequence
    signers_end = lp_end(data, v, blk_end)
    signer = v + 4
    signer_end = lp_end(data, signer, signers_end)
    sd = signer + 4
    sd_end = lp_end(data, sd, signer_end)
    p = sd + 4
    digests_end = lp_end(data, p, sd_end)
    p = digests_end
    certs_end = lp_end(data, p, sd_end)
    cp = p + 4
    certs = []
    while cp < certs_end:
        clen = u32(data, cp); cp += 4
        certs.append((clen, data[cp:cp+clen])); cp += clen
    return certs

def get_package(apk):
    raw = zipfile.ZipFile(apk).read('AndroidManifest.xml')
    for enc in ('utf-16-le', 'latin1'):
        txt = raw.decode(enc, 'ignore')
        m = re.findall(r'(?:me\.weishu\.[a-z]+|com\.sukisu\.[a-z]+|com\.kernelsu\.[a-z]+|me\.bakasu[a-z.]*)', txt)
        if m: return max(set(m), key=len)
    return '?'

for apk in sys.argv[1:]:
    data = open(apk, 'rb').read()
    print('===', apk, '| package:', get_package(apk), '===')
    try:
        for i, (size, cert) in enumerate(parse(data)):
            print('  cert[%d] cert_size=%d sha256=%s' % (i, size, hashlib.sha256(cert).hexdigest()))
    except Exception as e:
        print('  ERROR:', repr(e))
