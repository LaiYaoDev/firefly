import { socket } from '@kit.NetworkKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { Constructor, HttpRequest, Container, Logger, MetricsCollector } from '@firefly/core';
import { WebSocketClient, WsMessage, WebSocketServerOptions } from './Types';
import {
  isWebSocketUpgrade,
  buildHandshakeResponse,
  decodeFrame,
  encodeTextFrame,
  encodeCloseFrame,
  encodeFrame,
  WsOpcode,
  WsFrame,
  validateFrame,
  isValidUTF8,
} from './WebSocketProtocol';
import { util } from '@kit.ArkTS';
import { getWsRoutes } from './Decorators';

interface WsHandlerDefinition {
  event: string;
  target: Constructor;
  methodName: string;
  paramHandlers: ESObject[];
}

interface SendOptions {
  data: ArrayBuffer;
}

interface MessageEvent {
  message: ArrayBuffer;
}

export class WsClient implements WebSocketClient {
  id: string;
  private connected: boolean = true;
  private tcpSocket: socket.TCPSocketConnection;
  lastActivity: number;
  missedPongs: number;
  pendingPing: boolean;
  fragments: Uint8Array[];
  fragmentedOpcode: number;

  constructor(id: string, tcpSocket: socket.TCPSocketConnection) {
    this.id = id;
    this.tcpSocket = tcpSocket;
    this.lastActivity = Date.now();
    this.missedPongs = 0;
    this.pendingPing = false;
    this.fragments = [];
    this.fragmentedOpcode = -1;
  }

  send(data: string | ArrayBuffer): void {
    if (!this.connected) return;
    try {
      let options: SendOptions;
      if (typeof data === 'string') {
        options = { data: encodeTextFrame(data) } as SendOptions;
      } else {
        options = { data: data } as SendOptions;
      }
      this.tcpSocket.send(options);
    } catch (e) {
      Logger.error('WsClient send error: %{public}s', JSON.stringify(e));
    }
  }

  close(code?: number, reason?: string): void {
    if (!this.connected) return;
    this.connected = false;
    try {
      const options: SendOptions = { data: encodeCloseFrame(code ?? 1000, reason ?? '') } as SendOptions;
      this.tcpSocket.send(options);
      this.tcpSocket.close();
    } catch (e) {
      // ignore
    }
  }

  isConnected(): boolean {
    return this.connected;
  }

  touch(): void {
    this.lastActivity = Date.now();
  }
}

export class WebSocketServer {
  private clients: Map<string, WsClient>;
  private handlers: WsHandlerDefinition[];
  private gatewayInstances: Map<Constructor, ESObject>;
  private container: Container | undefined;
  private options: Required<WebSocketServerOptions>;
  private heartbeats: Map<string, number>;
  private idleTimers: Map<string, number>;
  private metrics: MetricsCollector | undefined;
  private metricsEnabled: boolean;

  constructor(options?: WebSocketServerOptions) {
    this.clients = new Map();
    this.handlers = [];
    this.gatewayInstances = new Map();
    this.heartbeats = new Map();
    this.idleTimers = new Map();
    this.metricsEnabled = false;
    this.options = {
      maxFrameSize: 1024 * 1024,
      maxMessageSize: 8 * 1024 * 1024,
      heartbeatInterval: 30000,
      idleTimeout: 120000,
      subprotocols: [],
    };
    if (options) {
      if (options.maxFrameSize !== undefined) {
        this.options.maxFrameSize = options.maxFrameSize;
      }
      if (options.maxMessageSize !== undefined) {
        this.options.maxMessageSize = options.maxMessageSize;
      }
      if (options.heartbeatInterval !== undefined) {
        this.options.heartbeatInterval = options.heartbeatInterval;
      }
      if (options.idleTimeout !== undefined) {
        this.options.idleTimeout = options.idleTimeout;
      }
      if (options.subprotocols !== undefined) {
        this.options.subprotocols = options.subprotocols;
      }
    }
  }

  setContainer(container: Container): void {
    this.container = container;
  }

  setMetricsCollector(metrics: MetricsCollector, enabled: boolean): void {
    this.metrics = metrics;
    this.metricsEnabled = enabled;
  }

  registerGateway(gatewayClass: Constructor): void {
    if (!this.container) return;
    const instance: ESObject = this.container.resolve(gatewayClass) as ESObject;
    this.gatewayInstances.set(gatewayClass, instance);

    const routeDefs: ESObject[] = getWsRoutes(gatewayClass);
    for (let i = 0; i < routeDefs.length; i++) {
      const routeDef: ESObject = routeDefs[i];
      const event: string = (routeDef as RouteDef).event;
      const methodName: string = (routeDef as RouteDef).methodName;
      const paramHandlers: ESObject[] = (routeDef as RouteDef).paramHandlers;
      this.handlers.push({
        event: event,
        target: gatewayClass,
        methodName: methodName,
        paramHandlers: paramHandlers,
      });
    }
  }

  async tryUpgrade(req: HttpRequest, clientSocket: socket.TCPSocketConnection): Promise<boolean> {
    if (!isWebSocketUpgrade(req)) {
      return false;
    }

    const secKey: string = req.headers['sec-websocket-key'];
    if (!secKey) {
      return false;
    }

    const subprotocol: string | undefined = this.selectSubprotocol(req.headers['sec-websocket-protocol']);
    const handshake: string = await buildHandshakeResponse(secKey, subprotocol);
    const encoder: ESObject = new util.TextEncoder();
    const sendOptions: SendOptions = { data: encoder.encodeInto(handshake).buffer as ArrayBuffer };
    await clientSocket.send(sendOptions);

    const clientId: string = this.generateClientId();
    const wsClient: WsClient = new WsClient(clientId, clientSocket);
    this.clients.set(clientId, wsClient);
    if (this.metricsEnabled && this.metrics) {
      this.metrics.counter('websocket_connections_total');
      this.metrics.gauge('websocket_clients', this.clients.size);
    }
    this.startHeartbeat(clientId);
    this.startIdleTimer(clientId);

    this.gatewayInstances.forEach((instance: ESObject) => {
      const handler: ESObject = (instance as ESObject)['handleConnection'];
      if (handler) {
        handler.call(instance, wsClient);
      }
    });

    clientSocket.on('message', (value: MessageEvent) => {
      this.handleFrame(wsClient, value.message).catch((err: ESObject) => {
        Logger.error('WebSocket frame error: %{public}s', JSON.stringify(err));
        wsClient.close(1011, 'Internal error');
      });
    });

    clientSocket.on('error', () => {
      this.handleDisconnect(wsClient);
    });

    return true;
  }

  private selectSubprotocol(clientProtocolHeader: string | undefined): string | undefined {
    if (!clientProtocolHeader || !this.options.subprotocols || this.options.subprotocols.length === 0) {
      return undefined;
    }
    const clientProtocols: string[] = clientProtocolHeader.split(',').map((s: string) => s.trim());
    for (let i = 0; i < this.options.subprotocols.length; i++) {
      const serverProtocol: string = this.options.subprotocols[i];
      if (clientProtocols.indexOf(serverProtocol) >= 0) {
        return serverProtocol;
      }
    }
    return undefined;
  }

  private async handleFrame(client: WsClient, buffer: ArrayBuffer): Promise<void> {
    this.updateActivity(client.id);
    const frame: WsFrame | undefined = decodeFrame(buffer, this.options.maxFrameSize);
    if (!frame) {
      client.close(1009, 'Frame too large or malformed');
      return;
    }

    if (!frame.mask) {
      client.close(1002, 'Unmasked client frame');
      return;
    }

    const expectContinuation: boolean = client.fragments.length > 0;
    const validationError: number | undefined = validateFrame(frame, expectContinuation);
    if (validationError !== undefined) {
      client.close(validationError, 'Protocol error');
      return;
    }

    if (frame.opcode === WsOpcode.PING) {
      const pong: ArrayBuffer = encodeFrame(WsOpcode.PONG, frame.payload);
      client.send(pong);
      return;
    }

    if (frame.opcode === WsOpcode.PONG) {
      client.missedPongs = 0;
      client.pendingPing = false;
      return;
    }

    if (frame.opcode === WsOpcode.CLOSE) {
      this.handleDisconnect(client);
      return;
    }

    if (frame.opcode === WsOpcode.TEXT) {
      client.fragmentedOpcode = WsOpcode.TEXT;
    } else if (frame.opcode === WsOpcode.BINARY) {
      client.fragmentedOpcode = WsOpcode.BINARY;
    }
    client.fragments.push(frame.payload);

    let totalFragmentSize: number = 0;
    for (let i = 0; i < client.fragments.length; i++) {
      totalFragmentSize += client.fragments[i].length;
    }
    if (totalFragmentSize > this.options.maxMessageSize) {
      this.clearFragments(client);
      client.close(1009, 'Message too large');
      return;
    }

    if (frame.fin) {
      const fullPayload: Uint8Array = this.combineFragments(client.fragments);
      this.clearFragments(client);

      if (client.fragmentedOpcode === WsOpcode.TEXT) {
        if (!isValidUTF8(fullPayload)) {
          client.close(1007, 'Invalid UTF-8');
          return;
        }
        const textDecoder: util.TextDecoder = util.TextDecoder.create('utf-8');
        const text: string = textDecoder.decodeToString(fullPayload);
        let message: WsMessage<ESObject>;
        try {
          message = JSON.parse(text) as WsMessage<ESObject>;
        } catch {
          message = { event: 'message', data: text } as WsMessage<ESObject>;
        }
        await this.handleMessage(client, message);
      } else if (client.fragmentedOpcode === WsOpcode.BINARY) {
        const message: WsMessage<ESObject> = {
          event: 'binary',
          data: fullPayload.buffer as ESObject,
        } as WsMessage<ESObject>;
        await this.handleMessage(client, message);
      }
      client.fragmentedOpcode = -1;
    }
  }

  private clearFragments(client: WsClient): void {
    client.fragments = [];
    client.fragmentedOpcode = -1;
  }

  private combineFragments(fragments: Uint8Array[]): Uint8Array {
    let totalLength: number = 0;
    for (let i = 0; i < fragments.length; i++) {
      totalLength += fragments[i].length;
    }
    const result: Uint8Array = new Uint8Array(totalLength);
    let offset: number = 0;
    for (let i = 0; i < fragments.length; i++) {
      const fragment: Uint8Array = fragments[i];
      result.set(fragment, offset);
      offset += fragment.length;
    }
    return result;
  }

  private async handleMessage(client: WsClient, message: WsMessage<ESObject>): Promise<void> {
    if (this.metricsEnabled && this.metrics) {
      this.metrics.counter('websocket_messages_total', { event: message.event });
    }
    const handler: WsHandlerDefinition | undefined = this.findHandler(message.event);
    if (!handler) return;

    const instance: ESObject | undefined = this.gatewayInstances.get(handler.target);
    if (!instance) return;

    const args: ESObject[] = this.buildWsArgs(handler.paramHandlers, client, message);
    const method: ESObject = (instance as ESObject)[handler.methodName];
    if (method) {
      try {
        await method.call(instance, ...argsToArray(args));
      } catch (err) {
        Logger.error('WebSocket handler error: %{public}s', JSON.stringify(err));
      }
    }
  }

  private findHandler(event: string): WsHandlerDefinition | undefined {
    for (let i = 0; i < this.handlers.length; i++) {
      if (this.handlers[i].event === event) {
        return this.handlers[i];
      }
    }
    return undefined;
  }

  private buildWsArgs(paramHandlers: ESObject[], client: WebSocketClient, message: WsMessage<ESObject>): ESObject[] {
    const args: ESObject[] = [];
    for (let i = 0; i < paramHandlers.length; i++) {
      const handler: ESObject = paramHandlers[i];
      const type: string = (handler as ParamRecord).type;
      const key: string | undefined = (handler as ParamRecord).key;
      const index: number = (handler as ParamRecord).index;
      if (type === 'socket') {
        args[index] = client;
      } else if (type === 'message_body') {
        if (key) {
          args[index] = (message.data as ESObject)[key];
        } else {
          args[index] = message.data;
        }
      }
    }
    return args;
  }

  private handleDisconnect(client: WsClient): void {
    if (!client.isConnected()) return;
    this.clearTimers(client.id);
    client.close();
    this.clients.delete(client.id);
    if (this.metricsEnabled && this.metrics) {
      this.metrics.gauge('websocket_clients', this.clients.size);
    }

    this.gatewayInstances.forEach((instance: ESObject) => {
      const handler: ESObject = (instance as ESObject)['handleDisconnect'];
      if (handler) {
        handler.call(instance, client);
      }
    });
  }

  private clearTimers(clientId: string): void {
    const heartbeatId: number | undefined = this.heartbeats.get(clientId);
    if (heartbeatId !== undefined) {
      clearInterval(heartbeatId);
      this.heartbeats.delete(clientId);
    }
    const idleId: number | undefined = this.idleTimers.get(clientId);
    if (idleId !== undefined) {
      clearInterval(idleId);
      this.idleTimers.delete(clientId);
    }
  }

  private updateActivity(clientId: string): void {
    const client: WsClient | undefined = this.clients.get(clientId);
    if (client) {
      client.touch();
    }
  }

  private startHeartbeat(clientId: string): void {
    if (this.options.heartbeatInterval <= 0) {
      return;
    }
    const intervalId: number = setInterval(() => {
      const client: WsClient | undefined = this.clients.get(clientId);
      if (!client || !client.isConnected()) {
        this.clearTimers(clientId);
        return;
      }
      if (client.pendingPing) {
        client.missedPongs++;
        if (client.missedPongs >= 2) {
          client.close(1001, 'Heartbeat timeout');
          this.handleDisconnect(client);
          return;
        }
      }
      client.pendingPing = true;
      const ping: ArrayBuffer = encodeFrame(WsOpcode.PING, new Uint8Array(0));
      client.send(ping);
    }, this.options.heartbeatInterval);
    this.heartbeats.set(clientId, intervalId);
  }

  private startIdleTimer(clientId: string): void {
    if (this.options.idleTimeout <= 0) {
      return;
    }
    const intervalId: number = setInterval(() => {
      const client: WsClient | undefined = this.clients.get(clientId);
      if (!client || !client.isConnected()) {
        this.clearTimers(clientId);
        return;
      }
      if (Date.now() - client.lastActivity > this.options.idleTimeout) {
        client.close(1001, 'Idle timeout');
        this.handleDisconnect(client);
        return;
      }
    }, 5000);
    this.idleTimers.set(clientId, intervalId);
  }

  broadcast(event: string, data: ESObject, exclude?: string): void {
    const text: string = JSON.stringify({ event: event, data: data });
    this.clients.forEach((client: WsClient, id: string) => {
      if (exclude && id === exclude) return;
      client.touch();
      client.send(text);
    });
  }

  emitTo(clientId: string, event: string, data: ESObject): void {
    const client: WsClient | undefined = this.clients.get(clientId);
    if (client) {
      client.touch();
      client.send(JSON.stringify({ event: event, data: data }));
    }
  }

  close(): void {
    this.clients.forEach((client: WsClient, clientId: string) => {
      this.clearTimers(clientId);
      client.close(1001, 'Server shutting down');
    });
    this.clients.clear();
    this.heartbeats.clear();
    this.idleTimers.clear();
  }

  private generateClientId(): string {
    try {
      const random: cryptoFramework.Random = cryptoFramework.createRandom();
      const bytes: cryptoFramework.DataBlob = random.generateRandomSync(16);
      const arr: Uint8Array = new Uint8Array(bytes.data);
      let hex: string = '';
      for (let i: number = 0; i < arr.length; i++) {
        const byte: number = arr[i];
        hex += (byte < 16 ? '0' : '') + byte.toString(16);
      }
      return 'ws_' + Date.now() + '_' + hex;
    } catch (e) {
      return 'ws_' + Date.now() + '_' + Math.random().toString(36).slice(2, 9);
    }
  }
}

interface RouteDef {
  event: string;
  methodName: string;
  paramHandlers: ESObject[];
}

interface ParamRecord {
  type: string;
  key?: string;
  index: number;
}

function argsToArray(args: ESObject[]): ESObject[] {
  const result: ESObject[] = [];
  for (let i = 0; i < args.length; i++) {
    result.push(args[i]);
  }
  return result;
}
