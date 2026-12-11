import { describe, it, expect } from '@ohos/hypium';
import { util } from '@kit.ArkTS';
import {
  decodeFrame,
  encodeFrame,
  encodeTextFrame,
  encodeCloseFrame,
  buildHandshakeResponse,
  WsOpcode,
  WsFrame,
  validateFrame,
  isValidUTF8,
} from '../main/ets/websocket/WebSocketProtocol';

function maskPayload(payload: Uint8Array, key: Uint8Array): Uint8Array {
  const masked: Uint8Array = new Uint8Array(payload.length);
  for (let i: number = 0; i < payload.length; i++) {
    masked[i] = payload[i] ^ key[i % 4];
  }
  return masked;
}

function buildFrame(fin: boolean, opcode: number, mask: boolean, payload: Uint8Array, maskingKey?: Uint8Array): ArrayBuffer {
  const payloadLen: number = payload.length;
  let headerLen: number = 2;
  let payloadLenField: number = payloadLen;

  if (payloadLen > 65535) {
    headerLen += 8;
    payloadLenField = 127;
  } else if (payloadLen >= 126) {
    headerLen += 2;
    payloadLenField = 126;
  }

  if (mask) {
    headerLen += 4;
  }

  const buffer: ArrayBuffer = new ArrayBuffer(headerLen + payloadLen);
  const view: DataView = new DataView(buffer);
  let offset: number = 0;

  view.setUint8(offset++, (fin ? 0x80 : 0x00) | opcode);
  view.setUint8(offset++, (mask ? 0x80 : 0x00) | payloadLenField);

  if (payloadLenField === 126) {
    view.setUint16(offset, payloadLen);
    offset += 2;
  } else if (payloadLenField === 127) {
    const high: number = Math.floor(payloadLen / 0x100000000);
    const low: number = payloadLen % 0x100000000;
    view.setUint32(offset, high);
    view.setUint32(offset + 4, low);
    offset += 8;
  }

  const out: Uint8Array = new Uint8Array(buffer);
  if (mask) {
    const key: Uint8Array = maskingKey || new Uint8Array([0x12, 0x34, 0x56, 0x78]);
    out.set(key, offset);
    offset += 4;
    out.set(maskPayload(payload, key), offset);
  } else {
    out.set(payload, offset);
  }

  return buffer;
}

export default function webSocketProtocolTest() {
  describe('WebSocketProtocol', () => {
    it('should decode a masked text frame', 0, () => {
      const encoder: util.TextEncoder = new util.TextEncoder();
      const payload: Uint8Array = encoder.encodeInto('hello');
      const buffer: ArrayBuffer = buildFrame(true, WsOpcode.TEXT, true, payload);
      const frame = decodeFrame(buffer);
      expect(frame !== null).assertTrue();
      expect(frame!.fin).assertEqual(true);
      expect(frame!.opcode).assertEqual(WsOpcode.TEXT);
      expect(frame!.mask).assertEqual(true);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      const text: string = decoder.decodeToString(frame!.payload);
      expect(text).assertEqual('hello');
    });

    it('should reject unmasked client frame', 0, () => {
      const encoder: util.TextEncoder = new util.TextEncoder();
      const payload: Uint8Array = encoder.encodeInto('hello');
      const buffer: ArrayBuffer = buildFrame(true, WsOpcode.TEXT, false, payload);
      const frame = decodeFrame(buffer);
      expect(frame !== null).assertTrue();
      // Server side must check frame.mask === false and close 1002
      expect(frame!.mask).assertEqual(false);
    });

    it('should validate reserved opcodes', 0, () => {
      const encoder: util.TextEncoder = new util.TextEncoder();
      const payload: Uint8Array = encoder.encodeInto('x');
      const frame: WsFrame = { fin: true, opcode: 0x03, mask: true, payload: payload };
      const error = validateFrame(frame, false);
      expect(error).assertEqual(1002);
    });

    it('should validate UTF-8 text payload', 0, () => {
      const encoder: util.TextEncoder = new util.TextEncoder();
      const valid: Uint8Array = encoder.encodeInto('hello');
      expect(isValidUTF8(valid)).assertEqual(true);
    });

    it('should reject invalid UTF-8 payload', 0, () => {
      const invalid: Uint8Array = new Uint8Array([0xC0, 0x80]);
      expect(isValidUTF8(invalid)).assertEqual(false);
    });

    it('should encode text frame', 0, () => {
      const buffer: ArrayBuffer = encodeTextFrame('hello');
      const frame = decodeFrame(buffer);
      expect(frame !== null).assertTrue();
      expect(frame!.opcode).assertEqual(WsOpcode.TEXT);
      expect(frame!.mask).assertEqual(false);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      expect(decoder.decodeToString(frame!.payload)).assertEqual('hello');
    });

    it('should decode 126 extended length frame', 0, () => {
      const payload: Uint8Array = new Uint8Array(200);
      payload.fill(0xAB);
      const buffer: ArrayBuffer = buildFrame(true, WsOpcode.BINARY, true, payload);
      const frame = decodeFrame(buffer);
      expect(frame !== null).assertTrue();
      expect(frame!.opcode).assertEqual(WsOpcode.BINARY);
      expect(frame!.payload.length).assertEqual(200);
    });

    it('should decode 127 extended length frame', 0, () => {
      const payload: Uint8Array = new Uint8Array(70000);
      payload.fill(0xCD);
      const buffer: ArrayBuffer = buildFrame(true, WsOpcode.BINARY, true, payload);
      const frame = decodeFrame(buffer);
      expect(frame !== null).assertTrue();
      expect(frame!.opcode).assertEqual(WsOpcode.BINARY);
      expect(frame!.payload.length).assertEqual(70000);
    });

    it('should reject frame exceeding maxFrameSize', 0, () => {
      const payload: Uint8Array = new Uint8Array(100);
      const buffer: ArrayBuffer = buildFrame(true, WsOpcode.BINARY, true, payload);
      const frame = decodeFrame(buffer, 50);
      expect(frame === undefined).assertTrue();
    });

    it('should decode ping and pong frames', 0, () => {
      const encoder: util.TextEncoder = new util.TextEncoder();
      const pingPayload: Uint8Array = encoder.encodeInto('ping');
      const pingBuffer: ArrayBuffer = buildFrame(true, WsOpcode.PING, true, pingPayload);
      const pingFrame = decodeFrame(pingBuffer);
      expect(pingFrame !== null).assertTrue();
      expect(pingFrame!.opcode).assertEqual(WsOpcode.PING);

      const encodedPong: ArrayBuffer = encodeFrame(WsOpcode.PONG, pingPayload);
      const pongFrame = decodeFrame(encodedPong);
      expect(pongFrame !== null).assertTrue();
      expect(pongFrame!.opcode).assertEqual(WsOpcode.PONG);
      expect(pongFrame!.payload.length).assertEqual(4);
    });

    it('should encode close frame with code and reason', 0, () => {
      const buffer: ArrayBuffer = encodeCloseFrame(1000, 'normal');
      const frame = decodeFrame(buffer);
      expect(frame !== null).assertTrue();
      expect(frame!.opcode).assertEqual(WsOpcode.CLOSE);
      expect(frame!.payload.length).assertEqual(8);
      const code: number = (frame!.payload[0] << 8) | frame!.payload[1];
      expect(code).assertEqual(1000);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      expect(decoder.decodeToString(frame!.payload.slice(2))).assertEqual('normal');
    });

    it('should validate continuation frames', 0, () => {
      const payload: Uint8Array = new Uint8Array([0x01]);
      const cont: WsFrame = { fin: true, opcode: WsOpcode.CONTINUATION, mask: true, payload: payload };
      expect(validateFrame(cont, true) === undefined).assertTrue();
      expect(validateFrame(cont, false) === undefined).assertFalse();
    });

    it('should validate fragmented control frame as error', 0, () => {
      const payload: Uint8Array = new Uint8Array([0x01]);
      const ping: WsFrame = { fin: false, opcode: WsOpcode.PING, mask: true, payload: payload };
      expect(validateFrame(ping, false)).assertEqual(1002);
    });

    it('should generate valid handshake accept key', 0, async () => {
      const key: string = 'dGhlIHNhbXBsZSBub25jZQ==';
      const response: string = await buildHandshakeResponse(key);
      expect(response.indexOf('HTTP/1.1 101')).assertLarger(0);
      expect(response.indexOf('Sec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=')).assertLarger(0);
    });
  });
}
