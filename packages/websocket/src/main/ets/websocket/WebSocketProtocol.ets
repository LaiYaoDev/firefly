import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';

const WS_GUID: string = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';

export function isWebSocketUpgrade(req: ESObject): boolean {
  const headers: ESObject = (req as ESObject).headers;
  const connection: string = (headers['connection'] || '').toLowerCase();
  const upgrade: string = (headers['upgrade'] || '').toLowerCase();
  return connection.indexOf('upgrade') >= 0 && upgrade === 'websocket';
}

export async function buildHandshakeResponse(secWebSocketKey: string, subprotocol?: string): Promise<string> {
  const acceptKey: string = await generateAcceptKey(secWebSocketKey);
  const lines: string[] = [
    'HTTP/1.1 101 Switching Protocols',
    'Upgrade: websocket',
    'Connection: Upgrade',
    'Sec-WebSocket-Accept: ' + acceptKey,
  ];
  if (subprotocol) {
    lines.push('Sec-WebSocket-Protocol: ' + subprotocol);
  }
  lines.push('', '');
  return lines.join('\r\n');
}

async function generateAcceptKey(key: string): Promise<string> {
  const combined: string = key + WS_GUID;
  const encoder: util.TextEncoder = new util.TextEncoder();
  const data: Uint8Array = new Uint8Array(encoder.encodeInto(combined));
  const md: cryptoFramework.Md = cryptoFramework.createMd('SHA1');
  await md.update({ data: data });
  const hash: cryptoFramework.DataBlob = await md.digest();
  return uint8ArrayToBase64(new Uint8Array(hash.data));
}

function uint8ArrayToBase64(bytes: Uint8Array): string {
  const BASE64_CHARS: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  let result: string = '';
  let i: number = 0;
  while (i < bytes.length) {
    const byte1: number = bytes[i++];
    const byte2: number = i < bytes.length ? bytes[i++] : 0;
    const byte3: number = i < bytes.length ? bytes[i++] : 0;

    const bitmap: number = (byte1 << 16) | (byte2 << 8) | byte3;

    result += BASE64_CHARS.charAt((bitmap >> 18) & 63);
    result += BASE64_CHARS.charAt((bitmap >> 12) & 63);
    result += i - 2 < bytes.length ? BASE64_CHARS.charAt((bitmap >> 6) & 63) : '=';
    result += i - 1 < bytes.length ? BASE64_CHARS.charAt(bitmap & 63) : '=';
  }
  return result;
}

export interface WsFrame {
  fin: boolean;
  opcode: number;
  mask: boolean;
  payload: Uint8Array;
}

export enum WsOpcode {
  CONTINUATION = 0x0,
  TEXT = 0x1,
  BINARY = 0x2,
  CLOSE = 0x8,
  PING = 0x9,
  PONG = 0xa,
}

export function decodeFrame(buffer: ArrayBuffer, maxFrameSize: number = 1024 * 1024): WsFrame | undefined {
  const view: DataView = new DataView(buffer);
  let offset: number = 0;

  if (buffer.byteLength < 2) return undefined;

  const byte1: number = view.getUint8(offset++);
  const byte2: number = view.getUint8(offset++);

  const fin: boolean = !!(byte1 & 0x80);
  const opcode: number = byte1 & 0x0f;
  const mask: boolean = !!(byte2 & 0x80);
  let payloadLen: number = byte2 & 0x7f;

  if (payloadLen === 126) {
    if (buffer.byteLength < offset + 2) return undefined;
    payloadLen = view.getUint16(offset);
    offset += 2;
  } else if (payloadLen === 127) {
    if (buffer.byteLength < offset + 8) return undefined;
    const high: number = view.getUint32(offset);
    const low: number = view.getUint32(offset + 4);
    if (high > 0x1fffff) {
      // Exceeds safe integer range (2^53), reject
      return undefined;
    }
    payloadLen = high * 0x100000000 + low;
    offset += 8;
  }

  if (payloadLen > maxFrameSize) {
    return undefined;
  }

  let maskingKey: Uint8Array | undefined;
  if (mask) {
    if (buffer.byteLength < offset + 4) return undefined;
    maskingKey = new Uint8Array(buffer, offset, 4);
    offset += 4;
  }

  if (buffer.byteLength < offset + payloadLen) return undefined;
  const payload: Uint8Array = new Uint8Array(buffer, offset, payloadLen);

  if (maskingKey) {
    for (let i: number = 0; i < payload.length; i++) {
      payload[i] = payload[i] ^ maskingKey[i % 4];
    }
  }

  return { fin: fin, opcode: opcode, mask: mask, payload: payload };
}

export function encodeFrame(opcode: number, payload: Uint8Array): ArrayBuffer {
  let headerLen: number = 2;
  let payloadLenField: number = payload.length;

  if (payload.length > 65535) {
    headerLen += 8;
    payloadLenField = 127;
  } else if (payload.length >= 126) {
    headerLen += 2;
    payloadLenField = 126;
  }

  const buffer: ArrayBuffer = new ArrayBuffer(headerLen + payload.length);
  const view: DataView = new DataView(buffer);
  let offset: number = 0;

  view.setUint8(offset++, 0x80 | opcode);
  view.setUint8(offset++, payloadLenField);

  if (payloadLenField === 126) {
    view.setUint16(offset, payload.length);
    offset += 2;
  } else if (payloadLenField === 127) {
    const high: number = Math.floor(payload.length / 0x100000000);
    const low: number = payload.length % 0x100000000;
    view.setUint32(offset, high);
    view.setUint32(offset + 4, low);
    offset += 8;
  }

  const out: Uint8Array = new Uint8Array(buffer);
  out.set(payload, offset);
  return buffer;
}

export function encodeTextFrame(text: string): ArrayBuffer {
  const encoder: util.TextEncoder = new util.TextEncoder();
  return encodeFrame(WsOpcode.TEXT, new Uint8Array(encoder.encodeInto(text)));
}

export function encodeCloseFrame(code: number = 1000, reason: string = ''): ArrayBuffer {
  const encoder: util.TextEncoder = new util.TextEncoder();
  const reasonBytes: Uint8Array = new Uint8Array(encoder.encodeInto(reason));
  const payload: Uint8Array = new Uint8Array(2 + reasonBytes.length);
  payload[0] = (code >> 8) & 0xff;
  payload[1] = code & 0xff;
  payload.set(reasonBytes, 2);
  return encodeFrame(WsOpcode.CLOSE, payload);
}

export function validateFrame(frame: WsFrame, expectContinuation: boolean): number | undefined {
  const control: boolean = frame.opcode >= 0x8;

  // Control opcodes
  if (control) {
    if (!frame.fin) return 1002; // control frames must not be fragmented
    if (frame.opcode === WsOpcode.CLOSE && frame.payload.length > 125) return 1002;
    if (frame.opcode === WsOpcode.PING && frame.payload.length > 125) return 1002;
    if (frame.opcode === WsOpcode.PONG && frame.payload.length > 125) return 1002;
    return undefined;
  }

  // Data opcodes
  if (expectContinuation) {
    if (frame.opcode !== WsOpcode.CONTINUATION) return 1002;
  } else {
    if (frame.opcode !== WsOpcode.TEXT && frame.opcode !== WsOpcode.BINARY && frame.opcode !== WsOpcode.CONTINUATION) {
      return 1002;
    }
    if (frame.opcode === WsOpcode.CONTINUATION) return 1002; // unexpected continuation
  }

  // Reserved opcodes (3-7, B-F)
  if ((frame.opcode >= 0x3 && frame.opcode <= 0x7) || (frame.opcode >= 0xb && frame.opcode <= 0xf)) {
    return 1002;
  }

  return undefined;
}

export function isValidUTF8(bytes: Uint8Array): boolean {
  const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { fatal: true } as ESObject);
  try {
    decoder.decodeToString(bytes);
    return true;
  } catch (e) {
    return false;
  }
}
