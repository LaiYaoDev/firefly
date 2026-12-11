import { HttpRequest, HttpResponse, MultipartBody, UploadedFile } from './Types';
import { util } from '@kit.ArkTS';
import { parseMultipart } from './FileUploader';
import { HttpException, BadRequestException, PayloadTooLargeException, RequestHeaderFieldsTooLargeException } from '../common/HttpException';

export interface ParseOptions {
  maxHeaderSize?: number;
  maxBodySize?: number;
  maxFileSize?: number;
  maxFilesCount?: number;
}

export interface ParseResult {
  request?: HttpRequest;
  remaining?: ArrayBuffer;
  error?: HttpException;
}

const CRLFCRLF: Uint8Array = new Uint8Array([0x0D, 0x0A, 0x0D, 0x0A]);

export function tryParseRequest(buffer: ArrayBuffer, options?: ParseOptions): ParseResult {
  const maxHeaderSize: number = options?.maxHeaderSize ?? 8192;
  const maxBodySize: number = options?.maxBodySize ?? 1024 * 1024;

  const data: Uint8Array = new Uint8Array(buffer);

  // 1. Locate header end
  const headerEnd: number = indexOfSequence(data, CRLFCRLF, 0);
  if (headerEnd < 0) {
    if (data.length > maxHeaderSize) {
      return { error: new RequestHeaderFieldsTooLargeException() };
    }
    return { remaining: buffer };
  }

  if (headerEnd > maxHeaderSize) {
    return { error: new RequestHeaderFieldsTooLargeException() };
  }

  // 2. Decode only the header bytes
  const headerDecoder: util.TextDecoder = util.TextDecoder.create('utf-8');
  const headerBytes: Uint8Array = data.slice(0, headerEnd);
  const head: string = headerDecoder.decodeToString(headerBytes);

  // 3. Parse request line
  const lines: string[] = head.split('\r\n');
  if (lines.length === 0) {
    return { error: new BadRequestException('Empty request') };
  }

  const requestLine: string = lines[0];
  const parts: string[] = requestLine.split(' ');
  if (parts.length < 2) {
    return { error: new BadRequestException('Invalid request line') };
  }

  const method: string = parts[0].toUpperCase();
  const rawPath: string = parts[1];

  // 4. Parse headers
  const headers: Record<string, string> = parseHeaders(lines);

  // 5. Parse query string
  const pathParts: string[] = rawPath.split('?');
  const path: string = pathParts[0];
  const queryString: string = pathParts.length > 1 ? pathParts[1] : '';
  const query: Record<string, string> = parseQueryString(queryString);

  // 6. Determine body boundaries
  const bodyStart: number = headerEnd + 4;
  const bodyBuffer: ArrayBuffer = buffer.slice(bodyStart);
  const contentLength: number = parseContentLength(headers);
  const isChunked: boolean = (headers['transfer-encoding'] || '').toLowerCase().indexOf('chunked') >= 0;

  let parsedBodyBuffer: ArrayBuffer;
  let consumedBodyBytes: number;

  if (isChunked) {
    const chunkedResult: ChunkedParseResult = tryParseChunkedBody(bodyBuffer, maxBodySize);
    if (chunkedResult.error) {
      return { error: chunkedResult.error };
    }
    if (!chunkedResult.complete) {
      return { remaining: buffer };
    }
    parsedBodyBuffer = chunkedResult.body || new ArrayBuffer(0);
    consumedBodyBytes = chunkedResult.consumedBytes || 0;
  } else if (contentLength > 0) {
    if (bodyBuffer.byteLength < contentLength) {
      return { remaining: buffer };
    }
    if (contentLength > maxBodySize) {
      return { error: new PayloadTooLargeException() };
    }
    parsedBodyBuffer = bodyBuffer.slice(0, contentLength);
    consumedBodyBytes = contentLength;
  } else {
    parsedBodyBuffer = new ArrayBuffer(0);
    consumedBodyBytes = 0;
  }

  // 7. Decode body text only when needed
  const bodyText: string = parsedBodyBuffer.byteLength > 0
    ? headerDecoder.decodeToString(new Uint8Array(parsedBodyBuffer))
    : '';

  if (bodyText.length > maxBodySize) {
    return { error: new PayloadTooLargeException() };
  }

  // 8. Parse body according to content type
  const contentType: string = headers['content-type'] || '';
  let body: ESObject | string | undefined = bodyText;
  let files: UploadedFile[] | undefined;

  if (contentType.indexOf('application/json') >= 0 && bodyText.length > 0) {
    try {
      body = JSON.parse(bodyText);
    } catch {
      body = bodyText;
    }
  } else if (contentType.indexOf('multipart/form-data') >= 0) {
    const multipart: MultipartBody | undefined = parseMultipart(parsedBodyBuffer, contentType, {
      maxFileSize: options?.maxFileSize,
      maxFilesCount: options?.maxFilesCount,
    });
    if (multipart) {
      body = multipart.fields;
      files = multipart.files;
    }
  }

  const connectionHeader: string = headers['connection'] || '';
  const keepAlive: boolean = connectionHeader.toLowerCase() === 'keep-alive';

  const request: HttpRequest = {
    method: method,
    path: path,
    headers: headers,
    query: query,
    params: {},
    body: body,
    rawBody: bodyText,
    rawBuffer: parsedBodyBuffer,
    files: files,
    keepAlive: keepAlive,
  };

  // 9. Compute remaining bytes (next pipelined request)
  const totalConsumed: number = bodyStart + consumedBodyBytes;
  const remaining: ArrayBuffer | undefined = buffer.byteLength > totalConsumed
    ? buffer.slice(totalConsumed)
    : undefined;

  return { request: request, remaining: remaining };
}

export function parseRequest(buffer: ArrayBuffer, options?: ParseOptions): HttpRequest {
  const result: ParseResult = tryParseRequest(buffer, options);
  if (result.error) {
    throw result.error;
  }
  if (!result.request) {
    throw new BadRequestException('Incomplete request');
  }
  return result.request;
}

export function buildResponse(res: HttpResponse): ArrayBuffer {
  const statusCode: number = res.statusCode || 200;
  const statusText: string = getStatusText(statusCode);

  const headers: Record<string, string> = {};
  const resHeaders: Record<string, string> = res.headers;
  const headerKeys: string[] = Object.keys(resHeaders);
  for (let i = 0; i < headerKeys.length; i++) {
    const k: string = headerKeys[i];
    headers[k] = sanitizeHeaderValue(resHeaders[k]);
  }

  if (res.body instanceof ArrayBuffer) {
    const bodyBuffer: Uint8Array = new Uint8Array(res.body);
    if (!headers['Content-Length'] && !headers['Transfer-Encoding']) {
      headers['Content-Length'] = String(bodyBuffer.byteLength);
    }
    const headerLines: string = buildHeaderLines(headers);
    const headText: string = 'HTTP/1.1 ' + statusCode + ' ' + statusText + '\r\n' + headerLines + '\r\n\r\n';
    const encoder: util.TextEncoder = new util.TextEncoder();
    const headBuffer: Uint8Array = encoder.encodeInto(headText);
    const totalLength: number = headBuffer.byteLength + bodyBuffer.byteLength;
    const combined: Uint8Array = new Uint8Array(totalLength);
    combined.set(new Uint8Array(headBuffer), 0);
    combined.set(bodyBuffer, headBuffer.byteLength);
    return combined.buffer;
  }

  let bodyStr: string;
  if (typeof res.body === 'string') {
    bodyStr = res.body;
    if (!headers['Content-Type']) {
      headers['Content-Type'] = 'text/plain; charset=utf-8';
    }
  } else {
    bodyStr = JSON.stringify(res.body || {});
    if (!headers['Content-Type']) {
      headers['Content-Type'] = 'application/json; charset=utf-8';
    }
  }

  const encoder2: util.TextEncoder = new util.TextEncoder();
  const encoded: Uint8Array = encoder2.encodeInto(bodyStr);
  if (!headers['Content-Length'] && !headers['Transfer-Encoding']) {
    headers['Content-Length'] = String(encoded.length);
  }

  const headerLines2: string = buildHeaderLines(headers);
  const raw: string = 'HTTP/1.1 ' + statusCode + ' ' + statusText + '\r\n' + headerLines2 + '\r\n\r\n' + bodyStr;
  const result: Uint8Array = encoder2.encodeInto(raw);
  return result.buffer;
}

function buildHeaderLines(headers: Record<string, string>): string {
  const keys: string[] = Object.keys(headers);
  const lines: string[] = [];
  for (let i = 0; i < keys.length; i++) {
    const k: string = keys[i];
    lines.push(k + ': ' + headers[k]);
  }
  return lines.join('\r\n');
}

function sanitizeHeaderValue(value: string): string {
  return value.replace(/[\r\n\x00]/g, '');
}

function getStatusText(code: number): string {
  if (code === 200) return 'OK';
  if (code === 201) return 'Created';
  if (code === 204) return 'No Content';
  if (code === 400) return 'Bad Request';
  if (code === 401) return 'Unauthorized';
  if (code === 403) return 'Forbidden';
  if (code === 404) return 'Not Found';
  if (code === 405) return 'Method Not Allowed';
  if (code === 413) return 'Payload Too Large';
  if (code === 431) return 'Request Header Fields Too Large';
  if (code === 500) return 'Internal Server Error';
  if (code === 503) return 'Service Unavailable';
  return 'Unknown';
}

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

function indexOfCrLf(data: Uint8Array, start: number): number {
  return indexOfSequence(data, new Uint8Array([0x0D, 0x0A]), start);
}

function parseHeaders(lines: string[]): Record<string, string> {
  const headers: Record<string, string> = {};
  for (let i = 1; i < lines.length; i++) {
    const line: string = lines[i];
    const idx: number = line.indexOf(':');
    if (idx > 0) {
      const key: string = line.substring(0, idx).trim().toLowerCase();
      const value: string = line.substring(idx + 1).trim();
      headers[key] = value;
    }
  }
  return headers;
}

function parseContentLength(headers: Record<string, string>): number {
  const value: string = headers['content-length'];
  if (!value) {
    return 0;
  }
  const parsed: number = parseInt(value, 10);
  if (isNaN(parsed) || parsed < 0) {
    return 0;
  }
  return parsed;
}

function parseQueryString(queryString: string): Record<string, string> {
  const query: Record<string, string> = {};
  if (queryString.length === 0) {
    return query;
  }
  const pairs: string[] = queryString.split('&');
  for (let i = 0; i < pairs.length; i++) {
    const pair: string = pairs[i];
    const idx: number = pair.indexOf('=');
    if (idx > 0) {
      const k: string = pair.substring(0, idx);
      const v: string = pair.substring(idx + 1);
      try {
        query[decodeURIComponent(k)] = v ? decodeURIComponent(v) : '';
      } catch (e) {
        throw new BadRequestException('Invalid URL encoding in query string');
      }
    }
  }
  return query;
}

interface ChunkedParseResult {
  body?: ArrayBuffer;
  complete: boolean;
  consumedBytes?: number;
  error?: HttpException;
}

function tryParseChunkedBody(buffer: ArrayBuffer, maxBodySize: number): ChunkedParseResult {
  const data: Uint8Array = new Uint8Array(buffer);
  const chunks: Uint8Array[] = [];
  let offset: number = 0;
  let totalSize: number = 0;
  const sizeDecoder: util.TextDecoder = util.TextDecoder.create('utf-8');

  while (offset < data.length) {
    const lineEnd: number = indexOfCrLf(data, offset);
    if (lineEnd < 0) {
      return { complete: false };
    }

    const sizeBytes: Uint8Array = data.slice(offset, lineEnd);
    const sizeText: string = sizeDecoder.decodeToString(sizeBytes).trim();
    const chunkSize: number = parseInt(sizeText, 16);

    if (isNaN(chunkSize) || chunkSize < 0) {
      return { complete: true, error: new BadRequestException('Invalid chunk size') };
    }
    if (chunkSize > maxBodySize) {
      return { complete: true, error: new PayloadTooLargeException('Chunk too large') };
    }

    offset = lineEnd + 2;

    if (chunkSize === 0) {
      // Final chunk; need final CRLF
      if (offset + 2 > data.length) {
        return { complete: false };
      }
      if (data[offset] !== 0x0D || data[offset + 1] !== 0x0A) {
        return { complete: true, error: new BadRequestException('Missing final chunk terminator') };
      }
      offset += 2;
      break;
    }

    if (offset + chunkSize + 2 > data.length) {
      return { complete: false };
    }

    const chunk: Uint8Array = data.slice(offset, offset + chunkSize);
    chunks.push(chunk);
    totalSize += chunkSize;

    if (totalSize > maxBodySize) {
      return { complete: true, error: new PayloadTooLargeException('Chunked body too large') };
    }

    offset += chunkSize;

    if (data[offset] !== 0x0D || data[offset + 1] !== 0x0A) {
      return { complete: true, error: new BadRequestException('Missing chunk terminator') };
    }
    offset += 2;
  }

  if (totalSize === 0) {
    return { body: new ArrayBuffer(0), complete: true, consumedBytes: offset };
  }

  const out: ArrayBuffer = new ArrayBuffer(totalSize);
  const result: Uint8Array = new Uint8Array(out);
  let pos: number = 0;
  for (let i: number = 0; i < chunks.length; i++) {
    const chunk: Uint8Array = chunks[i];
    result.set(chunk, pos);
    pos += chunk.length;
  }
  return { body: out, complete: true, consumedBytes: offset };
}

function parseChunkedBody(buffer: ArrayBuffer, maxBodySize: number): ArrayBuffer {
  const result: ChunkedParseResult = tryParseChunkedBody(buffer, maxBodySize);
  if (result.error) {
    throw result.error;
  }
  if (!result.complete) {
    throw new BadRequestException('Invalid chunked encoding');
  }
  return result.body || new ArrayBuffer(0);
}
