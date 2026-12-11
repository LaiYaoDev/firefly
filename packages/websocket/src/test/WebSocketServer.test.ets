import { describe, it, expect } from '@ohos/hypium';
import { WebSocketServer } from '../main/ets/websocket/WebSocketServer';

export default function webSocketServerTest() {
  describe('WebSocketServer', () => {
    it('should instantiate with default options', 0, () => {
      const server: WebSocketServer = new WebSocketServer();
      expect(server !== null).assertTrue();
    });

    it('should close without active clients', 0, () => {
      const server: WebSocketServer = new WebSocketServer();
      server.close();
      expect(true).assertTrue();
    });
  });
}
