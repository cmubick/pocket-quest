// Minimal zip: stored (uncompressed) entries only, as spec/game-format.md asks. Mirrors PocketQuestKit's Zip.

const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let i = 0; i < 256; i++) {
    let c = i;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    t[i] = c >>> 0;
  }
  return t;
})();

export function crc32(data: Uint8Array): number {
  let c = 0xffffffff;
  for (const b of data) c = CRC_TABLE[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

class Writer {
  private parts: number[] = [];
  get length() {
    return this.parts.length;
  }
  u16(v: number) {
    this.parts.push(v & 0xff, (v >>> 8) & 0xff);
  }
  u32(v: number) {
    this.u16(v & 0xffff);
    this.u16((v >>> 16) & 0xffff);
  }
  bytes(b: Uint8Array) {
    for (const x of b) this.parts.push(x);
  }
  done() {
    return Uint8Array.from(this.parts);
  }
}

export function zipStore(entries: [name: string, body: Uint8Array][]): Uint8Array {
  const out = new Writer();
  const central = new Writer();
  for (const [name, body] of entries) {
    const nameBytes = new TextEncoder().encode(name);
    const crc = crc32(body);
    const offset = out.length;
    out.u32(0x04034b50);
    out.u16(20); out.u16(0x0800); out.u16(0); // version, flags (UTF-8 names), stored
    out.u16(0); out.u16(0x21); // 00:00, 1980-01-01
    out.u32(crc); out.u32(body.length); out.u32(body.length);
    out.u16(nameBytes.length); out.u16(0);
    out.bytes(nameBytes); out.bytes(body);

    central.u32(0x02014b50);
    central.u16(20); central.u16(20); central.u16(0x0800); central.u16(0);
    central.u16(0); central.u16(0x21);
    central.u32(crc); central.u32(body.length); central.u32(body.length);
    central.u16(nameBytes.length); central.u16(0); central.u16(0);
    central.u16(0); central.u16(0); central.u32(0);
    central.u32(offset);
    central.bytes(nameBytes);
  }
  const centralOffset = out.length;
  const centralBytes = central.done();
  out.bytes(centralBytes);
  out.u32(0x06054b50);
  out.u16(0); out.u16(0);
  out.u16(entries.length); out.u16(entries.length);
  out.u32(centralBytes.length); out.u32(centralOffset);
  out.u16(0);
  return out.done();
}

export class ZipError extends Error {}

/** Read every entry of a stored zip. Compressed entries are refused. */
export function zipRead(d: Uint8Array): Map<string, Uint8Array> {
  const u16 = (i: number) => d[i] | (d[i + 1] << 8);
  const u32 = (i: number) => (u16(i) | (u16(i + 2) << 16)) >>> 0;
  if (d.length < 22) throw new ZipError('not a zip');
  let eocd = -1;
  for (let i = d.length - 22; i >= Math.max(0, d.length - 22 - 65535); i--) {
    if (u32(i) === 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw new ZipError('not a zip');
  const count = u16(eocd + 10);
  let p = u32(eocd + 16);
  const files = new Map<string, Uint8Array>();
  for (let n = 0; n < count; n++) {
    if (p + 46 > d.length || u32(p) !== 0x02014b50) throw new ZipError('not a zip');
    const method = u16(p + 10);
    const size = u32(p + 20);
    const nameLen = u16(p + 28), extraLen = u16(p + 30), commentLen = u16(p + 32);
    const local = u32(p + 42);
    const name = new TextDecoder().decode(d.subarray(p + 46, p + 46 + nameLen));
    if (method !== 0) throw new ZipError(`compressed entry: ${name}`);
    if (local + 30 > d.length || u32(local) !== 0x04034b50) throw new ZipError('not a zip');
    const start = local + 30 + u16(local + 26) + u16(local + 28);
    if (start + size > d.length) throw new ZipError('not a zip');
    files.set(name, d.slice(start, start + size));
    p += 46 + nameLen + extraLen + commentLen;
  }
  return files;
}
