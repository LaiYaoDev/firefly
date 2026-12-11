export interface WebSocketClient {
  id: string;
  send(data: string | ArrayBuffer): void;
  close(code?: number, reason?: string): void;
  isConnected(): boolean;
}

export interface WebSocketGatewayMetadata {
  namespace?: string;
  path?: string;
}

export interface WebSocketServerOptions {
  maxFrameSize?: number;
  maxMessageSize?: number;
  heartbeatInterval?: number;
  idleTimeout?: number;
  subprotocols?: string[];
}

export interface WsMessage<T = ESObject> {
  event: string;
  data: T;
}

export interface OnGatewayConnection {
  handleConnection(client: WebSocketClient): void | Promise<void>;
}

export interface OnGatewayDisconnect {
  handleDisconnect(client: WebSocketClient): void | Promise<void>;
}
