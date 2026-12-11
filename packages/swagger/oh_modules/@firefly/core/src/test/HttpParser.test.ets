import { describe, it, expect } from '@ohos/hypium';
import { util } from '@kit.ArkTS';
import { parseRequest, buildResponse, tryParseRequest } from '../main/ets/core/HttpParser';
import { HttpResponse } from '../main/ets/core/Types';
import { HttpException } from '../main/ets/common/HttpException';

function buildRequest(method: string, path: string, headers: string, body: string = ''): ArrayBuffer {
  const raw: string = `${method} ${path} HTTP/1.1\r\n${headers}\r\n\r\n${body}`;
  const encoder: util.TextEncoder = new util.TextEncoder();
  return encoder.encodeInto(raw).buffer;
}

function buildMultipartRequest(boundary: string, parts: { name: string; value: string }[], file?: { name: string; filename: string; contentType: string; data: Uint8Array }): ArrayBuffer {
  const encoder: util.TextEncoder = new util.TextEncoder();
  const chunks: Uint8Array[] = [];
  for (let i = 0; i < parts.length; i++) {
    const part = parts[i];
    const header: string = `--${boundary}\r\nContent-Disposition: form-data; name="${part.name}"\r\n\r\n`;
    chunks.push(encoder.encodeInto(header));
    chunks.push(encoder.encodeInto(part.value));
    chunks.push(encoder.encodeInto('\r\n'));
  }
  if (file) {
    const header: string = `--${boundary}\r\nContent-Disposition: form-data; name="${file.name}"; filename="${file.filename}"\r\nContent-Type: ${file.contentType}\r\n\r\n`;
    chunks.push(encoder.encodeInto(header));
    chunks.push(file.data);
    chunks.push(encoder.encodeInto('\r\n'));
  }
  chunks.push(encoder.encodeInto(`--${boundary}--\r\n`));

  let total: number = 0;
  for (let i = 0; i < chunks.length; i++) {
    total += chunks[i].length;
  }
  const result: Uint8Array = new Uint8Array(total);
  let offset: number = 0;
  for (let i = 0; i < chunks.length; i++) {
    result.set(chunks[i], offset);
    offset += chunks[i].length;
  }
  return result.buffer;
}

export default function httpParserTest() {
  describe('HttpParser', () => {
    it('should parse Connection: keep-alive', 0, () => {
      const buffer: ArrayBuffer = buildRequest('GET', '/hello', 'Connection: keep-alive\r\n', '');
      const req = parseRequest(buffer);
      expect(req.keepAlive).assertEqual(true);
    });

    it('should default keepAlive to false', 0, () => {
      const buffer: ArrayBuffer = buildRequest('GET', '/hello', '', '');
      const req = parseRequest(buffer);
      expect(req.keepAlive ?? false).assertEqual(false);
    });

    it('should decode chunked request body', 0, () => {
      const headers: string = 'Transfer-Encoding: chunked\r\nContent-Type: application/json';
      const body: string = '7\r\n{"a":1\r\n6\r\n,"b":2}\r\n0\r\n\r\n';
      const buffer: ArrayBuffer = buildRequest('POST', '/data', headers, body);
      const req = parseRequest(buffer);
      expect(JSON.stringify(req.body)).assertEqual('{"a":1,"b":2}');
    });

    it('should sanitize header values with CRLF', 0, () => {
      const res: HttpResponse = {
        statusCode: 200,
        headers: { 'X-Custom': 'value\r\nInjection: true' },
        body: 'ok',
      };
      const responseBuffer: ArrayBuffer = buildResponse(res);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      const text: string = decoder.decodeToString(new Uint8Array(responseBuffer));
      expect(text.indexOf('Injection')).assertEqual(-1);
      expect(text.indexOf('value\r\nInjection')).assertEqual(-1);
    });

    it('should set Content-Length for ArrayBuffer body', 0, () => {
      const payload: Uint8Array = new Uint8Array([0x00, 0x01, 0x02, 0x03]);
      const res: HttpResponse = {
        statusCode: 200,
        headers: {},
        body: payload.buffer,
      };
      const responseBuffer: ArrayBuffer = buildResponse(res);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      const text: string = decoder.decodeToString(new Uint8Array(responseBuffer));
      expect(text.indexOf('Content-Length: 4')).assertLarger(0);
    });

    it('should parse multipart form-data request', 0, () => {
      const boundary: string = '----WebKitFormBoundary';
      const bodyBuffer: ArrayBuffer = buildMultipartRequest(boundary, [
        { name: 'name', value: 'Alice' },
        { name: 'age', value: '30' },
      ], {
        name: 'avatar',
        filename: 'avatar.png',
        contentType: 'image/png',
        data: new Uint8Array([0x89, 0x50, 0x4E, 0x47]),
      });
      const headers: string = `Content-Type: multipart/form-data; boundary=${boundary}\r\nContent-Length: ${bodyBuffer.byteLength}`;
      const encoder: util.TextEncoder = new util.TextEncoder();
      const headBytes: Uint8Array = encoder.encodeInto(`POST /upload HTTP/1.1\r\n${headers}\r\n\r\n`);
      const full: Uint8Array = new Uint8Array(headBytes.length + bodyBuffer.byteLength);
      full.set(headBytes, 0);
      full.set(new Uint8Array(bodyBuffer), headBytes.length);

      const req = parseRequest(full.buffer);
      expect(req.body !== undefined).assertTrue();
      expect((req.body as ESObject)['name']).assertEqual('Alice');
      expect((req.body as ESObject)['age']).assertEqual('30');
      expect(req.files !== undefined).assertTrue();
      expect(req.files!.length).assertEqual(1);
      expect(req.files![0].originalname).assertEqual('avatar.png');
      expect(req.files![0].mimetype).assertEqual('image/png');
    });

    it('should reject invalid request line', 0, () => {
      const encoder: util.TextEncoder = new util.TextEncoder();
      const buffer: ArrayBuffer = encoder.encodeInto('INVALID\r\n\r\n').buffer;
      try {
        parseRequest(buffer);
        expect(false).assertTrue();
      } catch (e) {
        expect((e as Error).message).assertContain('Invalid request line');
      }
    });

    it('should reject header exceeding maxHeaderSize', 0, () => {
      const largeHeader: string = 'X-Large: ' + 'a'.repeat(1024);
      const buffer: ArrayBuffer = buildRequest('GET', '/hello', largeHeader, '');
      try {
        parseRequest(buffer, { maxHeaderSize: 100 });
        expect(false).assertTrue();
      } catch (e) {
        expect((e as HttpException).statusCode).assertEqual(431);
      }
    });

    it('should reject body exceeding maxBodySize', 0, () => {
      const body: string = 'a'.repeat(1024);
      const headers: string = `Content-Type: text/plain\r\nContent-Length: ${body.length}`;
      const buffer: ArrayBuffer = buildRequest('POST', '/data', headers, body);
      try {
        parseRequest(buffer, { maxBodySize: 100 });
        expect(false).assertTrue();
      } catch (e) {
        expect((e as HttpException).statusCode).assertEqual(413);
      }
    });

    it('should keep last value for repeated query keys', 0, () => {
      const buffer: ArrayBuffer = buildRequest('GET', '/search?tag=a&tag=b', '', '');
      const req = parseRequest(buffer);
      expect(req.query['tag']).assertEqual('b');
    });

    it('should fall back to string body when JSON is invalid', 0, () => {
      const headers: string = 'Content-Type: application/json\r\nContent-Length: 7';
      const buffer: ArrayBuffer = buildRequest('POST', '/data', headers, 'not-json');
      const req = parseRequest(buffer);
      expect(typeof req.body).assertEqual('string');
      expect(req.body as string).assertEqual('not-json');
    });

    it('should return incomplete result for partial request', 0, () => {
      const encoder: util.TextEncoder = new util.TextEncoder();
      const buffer: ArrayBuffer = encoder.encodeInto('GET /hello HTTP/1.1\r\nHost: localhost').buffer;
      const result = tryParseRequest(buffer);
      expect(result.request === undefined).assertTrue();
      expect(result.error === undefined).assertTrue();
      expect(result.remaining !== undefined).assertTrue();
    });

    it('should parse pipelined requests and return remaining', 0, () => {
      const encoder: util.TextEncoder = new util.TextEncoder();
      const raw: string = 'GET /first HTTP/1.1\r\n\r\nGET /second HTTP/1.1\r\n\r\n';
      const buffer: ArrayBuffer = encoder.encodeInto(raw).buffer;
      const result = tryParseRequest(buffer);
      expect(result.request !== undefined).assertTrue();
      expect(result.request!.path).assertEqual('/first');
      expect(result.remaining !== undefined).assertTrue();
      const second = tryParseRequest(result.remaining!);
      expect(second.request !== undefined).assertTrue();
      expect(second.request!.path).assertEqual('/second');
    });
  });
}
