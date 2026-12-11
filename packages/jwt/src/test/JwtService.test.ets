import { describe, beforeAll, beforeEach, afterEach, afterAll, it, expect } from '@ohos/hypium';
import { JwtService } from '../main/ets/jwt/JwtService';

export default function jwtServiceTest() {
  describe('JwtService', () => {
    it('should sign and verify token with HS256', 0, async () => {
      const service = new JwtService('test-secret');
      const token = await service.sign({ sub: 'user1' }, { expiresIn: 3600 });
      expect(token.length).assertLarger(0);

      const payload = await service.verify(token);
      expect(payload.sub).assertEqual('user1');
      expect(payload.exp).assertLarger(0);
    });

    it('should reject alg: none token', 0, async () => {
      const service = new JwtService('test-secret');
      const header = 'eyJhbGciOiJub25lIiwidHlwIjoiSldUIn0'; // {"alg":"none","typ":"JWT"}
      const payload = 'eyJzdWIiOiJ1c2VyMSJ9'; // {"sub":"user1"}
      const token = header + '.' + payload + '.';

      try {
        await service.verify(token);
        expect(false).assertTrue();
      } catch (e) {
        expect((e as Error).message.indexOf('algorithm') >= 0).assertTrue();
      }
    });

    it('should reject expired token', 0, async () => {
      const service = new JwtService('test-secret');
      const token = await service.sign({ sub: 'user1' }, { expiresIn: -1 });

      try {
        await service.verify(token);
        expect(false).assertTrue();
      } catch (e) {
        expect((e as Error).message.indexOf('expired') >= 0).assertTrue();
      }
    });

    it('should reject tampered signature', 0, async () => {
      const service = new JwtService('test-secret');
      const token = await service.sign({ sub: 'user1' }, { expiresIn: 3600 });
      const tampered = token.slice(0, -5) + 'xxxxx';

      try {
        await service.verify(tampered);
        expect(false).assertTrue();
      } catch (e) {
        expect((e as Error).message.indexOf('signature') >= 0 || (e as Error).message.indexOf('malformed') >= 0).assertTrue();
      }
    });
  });
}
