import { describe, it, expect } from '@ohos/hypium';
import { util } from '@kit.ArkTS';
import { parseMultipart } from '../main/ets/core/FileUploader';

interface MultipartPart {
  name: string;
  filename?: string;
  contentType?: string;
  body: Uint8Array;
}

function buildMultipartBody(boundary: string, parts: MultipartPart[]): ArrayBuffer {
  const encoder: util.TextEncoder = new util.TextEncoder();
  const chunks: Uint8Array[] = [];
  for (let i: number = 0; i < parts.length; i++) {
    const part = parts[i];
    const header: string = part.filename
      ? `--${boundary}\r\nContent-Disposition: form-data; name="${part.name}"; filename="${part.filename}"\r\nContent-Type: ${part.contentType || 'application/octet-stream'}\r\n\r\n`
      : `--${boundary}\r\nContent-Disposition: form-data; name="${part.name}"\r\n\r\n`;
    chunks.push(encoder.encodeInto(header));
    chunks.push(part.body);
    chunks.push(encoder.encodeInto('\r\n'));
  }
  chunks.push(encoder.encodeInto(`--${boundary}--\r\n`));

  let total: number = 0;
  for (let i: number = 0; i < chunks.length; i++) {
    total += chunks[i].length;
  }
  const result: Uint8Array = new Uint8Array(total);
  let offset: number = 0;
  for (let i: number = 0; i < chunks.length; i++) {
    result.set(chunks[i], offset);
    offset += chunks[i].length;
  }
  return result.buffer;
}

export default function fileUploaderTest() {
  describe('FileUploader', () => {
    it('should preserve binary file content', 0, () => {
      const boundary: string = '----WebKitFormBoundary';
      const binary: Uint8Array = new Uint8Array([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      const buffer: ArrayBuffer = buildMultipartBody(boundary, [
        { name: 'file', filename: 'image.png', contentType: 'image/png', body: binary },
      ]);
      const contentType: string = `multipart/form-data; boundary=${boundary}`;
      const result = parseMultipart(buffer, contentType);
      expect(result !== null).assertTrue();
      expect(result!.files.length).assertEqual(1);
      const file = result!.files[0];
      expect(file.size).assertEqual(binary.length);
      expect(file.mimetype).assertEqual('image/png');
      expect(file.originalname).assertEqual('image.png');
      expect(file.encoding).assertEqual('binary');
      const received: Uint8Array = new Uint8Array(file.buffer);
      expect(received.length).assertEqual(binary.length);
      for (let i: number = 0; i < binary.length; i++) {
        expect(received[i]).assertEqual(binary[i]);
      }
    });

    it('should parse text fields', 0, () => {
      const boundary: string = '----WebKitFormBoundary';
      const encoder: util.TextEncoder = new util.TextEncoder();
      const buffer: ArrayBuffer = buildMultipartBody(boundary, [
        { name: 'name', body: encoder.encodeInto('Alice') },
        { name: 'age', body: encoder.encodeInto('30') },
      ]);
      const contentType: string = `multipart/form-data; boundary=${boundary}`;
      const result = parseMultipart(buffer, contentType);
      expect(result !== null).assertTrue();
      expect(result!.fields['name']).assertEqual('Alice');
      expect(result!.fields['age']).assertEqual('30');
    });

    it('should reject files exceeding maxFileSize', 0, () => {
      const boundary: string = '----WebKitFormBoundary';
      const binary: Uint8Array = new Uint8Array([0x00, 0x01, 0x02]);
      const buffer: ArrayBuffer = buildMultipartBody(boundary, [
        { name: 'file', filename: 'big.bin', body: binary },
      ]);
      const contentType: string = `multipart/form-data; boundary=${boundary}`;
      try {
        parseMultipart(buffer, contentType, { maxFileSize: 1 });
        expect(false).assertTrue();
      } catch (e) {
        expect((e as Error).message).assertContain('File too large');
      }
    });

    it('should reject too many files exceeding maxFilesCount', 0, () => {
      const boundary: string = '----WebKitFormBoundary';
      const encoder: util.TextEncoder = new util.TextEncoder();
      const buffer: ArrayBuffer = buildMultipartBody(boundary, [
        { name: 'file', filename: 'a.bin', body: encoder.encodeInto('a') },
        { name: 'file', filename: 'b.bin', body: encoder.encodeInto('b') },
      ]);
      const contentType: string = `multipart/form-data; boundary=${boundary}`;
      try {
        parseMultipart(buffer, contentType, { maxFilesCount: 1 });
        expect(false).assertTrue();
      } catch (e) {
        expect((e as Error).message).assertContain('Too many files');
      }
    });

    it('should handle empty parts and final boundary', 0, () => {
      const boundary: string = '----WebKitFormBoundary';
      const encoder: util.TextEncoder = new util.TextEncoder();
      const buffer: ArrayBuffer = buildMultipartBody(boundary, [
        { name: 'empty', body: new Uint8Array(0) },
      ]);
      const contentType: string = `multipart/form-data; boundary=${boundary}`;
      const result = parseMultipart(buffer, contentType);
      expect(result !== null).assertTrue();
      expect(result!.fields['empty']).assertEqual('');
      expect(result!.files.length).assertEqual(0);
    });

    it('should preserve CRLF inside binary file body', 0, () => {
      const boundary: string = '----WebKitFormBoundary';
      const binary: Uint8Array = new Uint8Array([0x0D, 0x0A, 0x00, 0x0D, 0x0A]);
      const buffer: ArrayBuffer = buildMultipartBody(boundary, [
        { name: 'file', filename: 'data.bin', contentType: 'application/octet-stream', body: binary },
      ]);
      const contentType: string = `multipart/form-data; boundary=${boundary}`;
      const result = parseMultipart(buffer, contentType);
      expect(result !== null).assertTrue();
      expect(result!.files.length).assertEqual(1);
      const received: Uint8Array = new Uint8Array(result!.files[0].buffer);
      expect(received.length).assertEqual(binary.length);
      for (let i: number = 0; i < binary.length; i++) {
        expect(received[i]).assertEqual(binary[i]);
      }
    });

    it('should return undefined for malformed content type', 0, () => {
      const buffer: ArrayBuffer = new ArrayBuffer(0);
      const result = parseMultipart(buffer, 'text/plain');
      expect(result === undefined).assertTrue();
    });
  });
}
