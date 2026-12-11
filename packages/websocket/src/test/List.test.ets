import webSocketProtocolTest from './WebSocketProtocol.test';
import webSocketServerTest from './WebSocketServer.test';

export default function testsuite() {
  webSocketProtocolTest();
  webSocketServerTest();
}
