import { UploadedFile, MultipartBody } from './Types';
import { util } from '@kit.ArkTS';
import { PayloadTooLargeException } from '../common/HttpException';

export interface ParseMultipartOptions {
  maxFileSize?: number;
  maxFilesCount?: number;
}

const CRLF: Uint8Array = new Uint8Array([0x0D, 0x0A]);
const CRLFCRLF: Uint8Array = new Uint8Array([0x0D, 0x0A, 0x0D, 0x0A]);
const DASH: number = 0x2D; // '-'

function indexOfSequence(data: Uint8Array, seq: Uint8Array, start: number): number {
  if (seq.length === 0 || data.length < seq.length) {
    return -1;
  }
  const end: number = data.length - seq.length + 1;
  for (let i: number = start; i < end; i++) {
    let found: boolean = true;
    for (let j: number = 0; j < seq.length; j++) {
      if (data[i + j] !== seq[j]) {
        found = false;
        break;
      }
    }
    if (found) {
      return i;
    }
  }
  return -1;
}

function splitByBoundary(data: Uint8Array, boundary: Uint8Array): Uint8Array[] {
  const parts: Uint8Array[] = [];
  let start: number = 0;
  while (true) {
    const idx: number = indexOfSequence(data, boundary, start);
    if (idx < 0) {
      break;
    }
    if (idx > start) {
      parts.push(data.slice(start, idx));
    } else {
      parts.push(new Uint8Array(0));
    }
    start = idx + boundary.length;
  }
  if (start < data.length) {
    parts.push(data.slice(start));
  }
  return parts;
}

function startsWithCrLf(data: Uint8Array): boolean {
  return data.length >= 2 && data[0] === 0x0D && data[1] === 0x0A;
}

function endsWithCrLf(data: Uint8Array): boolean {
  return data.length >= 2 && data[data.length - 2] === 0x0D && data[data.length - 1] === 0x0A;
}

function stripLeadingCrLf(data: Uint8Array): Uint8Array {
  if (startsWithCrLf(data)) {
    return data.slice(2);
  }
  return data;
}

function stripTrailingCrLf(data: Uint8Array): Uint8Array {
  if (endsWithCrLf(data)) {
    return data.slice(0, data.length - 2);
  }
  return data;
}

export function parseMultipart(
  buffer: ArrayBuffer,
  contentType: string,
  options?: ParseMultipartOptions
): MultipartBody | undefined {
  const maxFileSize: number = options?.maxFileSize ?? 10 * 1024 * 1024;
  const maxFilesCount: number = options?.maxFilesCount ?? 10;

  const boundaryMatch: RegExpExecArray | null = /boundary=([^;\s]+)/.exec(contentType);
  if (!boundaryMatch) {
    return undefined;
  }

  const boundaryStr: string = '--' + boundaryMatch[1];
  const encoder: util.TextEncoder = new util.TextEncoder();
  const boundary: Uint8Array = encoder.encodeInto(boundaryStr);
  const data: Uint8Array = new Uint8Array(buffer);
  const parts: Uint8Array[] = splitByBoundary(data, boundary);

  const fields: Record<string, string> = {};
  const files: UploadedFile[] = [];

  for (let i: number = 0; i < parts.length; i++) {
    let part: Uint8Array = parts[i];
    if (part.length === 0) {
      continue;
    }

    // Final boundary ends with `--` (e.g. `--boundary--\r\n`)
    if (part.length >= 2 && part[0] === DASH && part[1] === DASH) {
      continue;
    }

    part = stripLeadingCrLf(part);
    if (part.length === 0) {
      continue;
    }

    const headerEndIndex: number = indexOfSequence(part, CRLFCRLF, 0);
    if (headerEndIndex < 0) {
      continue;
    }

    const headerBytes: Uint8Array = part.slice(0, headerEndIndex);
    const bodyBytes: Uint8Array = part.slice(headerEndIndex + 4);
    const body: Uint8Array = stripTrailingCrLf(bodyBytes);

    const headerDecoder: util.TextDecoder = util.TextDecoder.create('utf-8');
    const headerText: string = headerDecoder.decodeToString(headerBytes);

    const dispositionMatch: RegExpExecArray | null =
      /Content-Disposition:\s*form-data;\s*name="([^"]+)"(?:;\s*filename="([^"]+)")?/i.exec(headerText);
    if (!dispositionMatch) {
      continue;
    }

    const fieldname: string = dispositionMatch[1];
    const filename: string = dispositionMatch[2];

    if (filename && filename.length > 0) {
      if (files.length >= maxFilesCount) {
        throw new PayloadTooLargeException('Too many files');
      }
      if (body.byteLength > maxFileSize) {
        throw new PayloadTooLargeException('File too large');
      }

      const typeMatch: RegExpExecArray | null = /Content-Type:\s*([^\r\n]+)/i.exec(headerText);
      let mimetype: string = 'application/octet-stream';
      if (typeMatch) {
        mimetype = typeMatch[1].trim();
      }
      const fileBuffer: ArrayBuffer = new ArrayBuffer(body.byteLength);
      const fileView: Uint8Array = new Uint8Array(fileBuffer);
      fileView.set(body);
      const file: UploadedFile = new UploadedFile(
        fieldname,
        filename,
        mimetype,
        'binary',
        body.byteLength,
        fileBuffer
      );
      files.push(file);
    } else {
      const valueDecoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      fields[fieldname] = valueDecoder.decodeToString(body);
    }
  }

  const result: MultipartBody = { fields: fields, files: files };
  return result;
}
