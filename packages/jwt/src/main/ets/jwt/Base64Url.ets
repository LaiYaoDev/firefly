import { util } from '@kit.ArkTS';

const BASE64_CHARS: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

export function base64UrlEncode(str: string): string {
  const encoder: ESObject = new util.TextEncoder();
  const bytes: ESObject = encoder.encodeInto(str);
  return base64UrlEncodeBuffer(bytes.buffer as ArrayBuffer);
}

export function base64UrlEncodeBuffer(buffer: ArrayBuffer): string {
  const bytes: Uint8Array = new Uint8Array(buffer);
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
  return result.replace(/\+/g, '-').replace(/\//g, '_').replace(/=/g, '');
}

export function base64UrlDecode(str: string): string {
  const padding: string = '='.repeat((4 - (str.length % 4)) % 4);
  const base64: string = str.replace(/-/g, '+').replace(/_/g, '/') + padding;
  const buffer: ArrayBuffer = base64ToArrayBuffer(base64);
  const decoder: ESObject = util.TextDecoder.create('utf-8');
  return decoder.decodeToString(new Uint8Array(buffer));
}

export function base64UrlDecodeToBuffer(str: string): ArrayBuffer {
  const padding: string = '='.repeat((4 - (str.length % 4)) % 4);
  const base64: string = str.replace(/-/g, '+').replace(/_/g, '/') + padding;
  return base64ToArrayBuffer(base64);
}

function base64ToArrayBuffer(base64: string): ArrayBuffer {
  let binary: string = '';
  let i: number = 0;
  while (i < base64.length) {
    const c1: number = BASE64_CHARS.indexOf(base64.charAt(i++));
    const c2: number = BASE64_CHARS.indexOf(base64.charAt(i++));
    const c3: number = BASE64_CHARS.indexOf(base64.charAt(i++));
    const c4: number = BASE64_CHARS.indexOf(base64.charAt(i++));

    const b1: number = (c1 << 2) | (c2 >> 4);
    const b2: number = ((c2 & 15) << 4) | (c3 >> 2);
    const b3: number = ((c3 & 3) << 6) | c4;

    binary += String.fromCharCode(b1);
    if (c3 !== 64) binary += String.fromCharCode(b2);
    if (c4 !== 64) binary += String.fromCharCode(b3);
  }

  const len: number = binary.length;
  const bytes: Uint8Array = new Uint8Array(len);
  for (let j: number = 0; j < len; j++) {
    bytes[j] = binary.charCodeAt(j);
  }
  return bytes.buffer;
}
