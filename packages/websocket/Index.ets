// ========== @firefly/websocket — WebSocket 模块 ==========
export { WebSocketServer, WsClient } from './src/main/ets/websocket/WebSocketServer';
export {
  WebSocketGateway,
  SubscribeMessage,
  ConnectedSocket,
  MessageBody,
  getWebSocketGatewayMetadata,
  getWsRoutes,
} from './src/main/ets/websocket/Decorators';
export type { WsGatewayMetadata } from './src/main/ets/websocket/Decorators';
export {
  isWebSocketUpgrade,
  buildHandshakeResponse,
  decodeFrame,
  encodeFrame,
  encodeTextFrame,
  encodeCloseFrame,
  WsOpcode,
} from './src/main/ets/websocket/WebSocketProtocol';
export type {
  WebSocketClient,
  WebSocketGatewayMetadata,
  WebSocketServerOptions,
  WsMessage,
  OnGatewayConnection,
  OnGatewayDisconnect,
} from './src/main/ets/websocket/Types';
