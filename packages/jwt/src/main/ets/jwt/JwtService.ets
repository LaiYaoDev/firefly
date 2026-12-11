import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { base64UrlEncode, base64UrlEncodeBuffer, base64UrlDecode } from './Base64Url';
import { Injectable } from '@firefly/core';
import { JwtSignOptions, JwtVerifyOptions, JwtPayload } from './Types';

@Injectable()
export class JwtService {
  private secret: string;

  constructor(secret: string) {
    this.secret = secret;
  }

  async sign(payload: ESObject, options: JwtSignOptions = {}): Promise<string> {
    const header: ESObject = { alg: 'HS256', typ: 'JWT' };
    const now: number = Math.floor(Date.now() / 1000);

    const body: JwtPayload = {
      iat: now,
    };

    this.copyPayload(body, payload);

    if (options.expiresIn) {
      body.exp = now + options.expiresIn;
    }
    if (options.issuer) {
      body.iss = options.issuer;
    }
    if (options.audience) {
      body.aud = options.audience;
    }
    if (options.subject) {
      body.sub = options.subject;
    }

    const encodedHeader: string = base64UrlEncode(JSON.stringify(header));
    const encodedPayload: string = base64UrlEncode(JSON.stringify(body));
    const signingInput: string = encodedHeader + '.' + encodedPayload;

    const signatureBuffer: ArrayBuffer = await this.signHmac(signingInput);
    const encodedSignature: string = base64UrlEncodeBuffer(signatureBuffer);

    return signingInput + '.' + encodedSignature;
  }

  async verify(token: string, options: JwtVerifyOptions = {}): Promise<JwtPayload> {
    const parts: string[] = token.split('.');
    if (parts.length !== 3) {
      throw new Error('JWT malformed');
    }

    const encodedHeader: string = parts[0];
    const encodedPayload: string = parts[1];
    const encodedSignature: string = parts[2];

    let header: ESObject;
    try {
      header = JSON.parse(base64UrlDecode(encodedHeader));
    } catch {
      throw new Error('JWT header invalid');
    }

    if (header.alg !== 'HS256') {
      throw new Error('JWT algorithm not allowed');
    }

    const signingInput: string = encodedHeader + '.' + encodedPayload;
    const expectedSigBuffer: ArrayBuffer = await this.signHmac(signingInput);
    const expectedEncoded: string = base64UrlEncodeBuffer(expectedSigBuffer);
    if (encodedSignature !== expectedEncoded) {
      throw new Error('JWT signature mismatch');
    }

    let payload: JwtPayload;
    try {
      payload = JSON.parse(base64UrlDecode(encodedPayload));
    } catch {
      throw new Error('JWT payload invalid');
    }

    const now: number = Math.floor(Date.now() / 1000);
    const tolerance: number = options.clockTolerance || 0;

    if (payload.exp !== undefined && now > payload.exp + tolerance) {
      throw new Error('JWT expired');
    }

    if (payload.nbf !== undefined && now < payload.nbf - tolerance) {
      throw new Error('JWT not valid yet');
    }

    if (options.issuer && payload.iss !== options.issuer) {
      throw new Error('JWT issuer mismatch');
    }

    if (options.audience && payload.aud !== options.audience) {
      throw new Error('JWT audience mismatch');
    }

    return payload;
  }

  decode(token: string): JwtPayload | null {
    try {
      const parts: string[] = token.split('.');
      if (parts.length !== 3) return null;
      return JSON.parse(base64UrlDecode(parts[1]));
    } catch {
      return null;
    }
  }

  private copyPayload(target: JwtPayload, source: ESObject): void {
    const keys: string[] = Object.keys(source);
    for (let i = 0; i < keys.length; i++) {
      const key: string = keys[i];
      (target as ESObject)[key] = (source as ESObject)[key];
    }
  }

  private async signHmac(data: string): Promise<ArrayBuffer> {
    const encoder = new util.TextEncoder();
    const keyData: Uint8Array = encoder.encodeInto(this.secret);
    const textData: Uint8Array = encoder.encodeInto(data);

    const generator = cryptoFramework.createSymKeyGenerator('HMAC');
    const key = await generator.convertKey({ data: keyData });
    const mac = cryptoFramework.createMac('SHA256');
    await mac.init(key);
    await mac.update({ data: textData });
    const result = await mac.doFinal();

    return result.data.buffer;
  }
}
