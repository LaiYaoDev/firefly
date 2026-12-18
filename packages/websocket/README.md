# @firefly/websocket

Firefly WebServer 的 WebSocket 模块（HAR），实现 RFC 6455 服务端。

## 安装

```bash
ohpm i @firefly/websocket
```

## 内容

- **协议层**：`WebSocketProtocol` — 握手（SHA-1 + Base64）、帧编解码、分片重组、UTF-8 校验
- **服务器**：`WebSocketServer` / `WsClient` — 网关注册、消息路由、心跳（ping/pong）、空闲超时、metrics 接入
- **装饰器**：`@WebSocketGateway(namespace?)`、`@SubscribeMessage(event)`、`@ConnectedSocket()`、`@MessageBody(key?)`
- **生命周期接口**：`OnGatewayConnection` / `OnGatewayDisconnect`
- **选项**：`WebSocketServerOptions`（maxFrameSize / maxMessageSize / heartbeatInterval / idleTimeout / subprotocols）

## 接线（entry 侧显式注册）

```ts
import { WebSocketServer, getWebSocketGatewayMetadata } from '@firefly/websocket';

const wsServer = new WebSocketServer(config.webSocketOptions);
wsServer.setContainer(server.getContainer());
server.getProviders().forEach(p => {
  const cls = typeof p === 'function' ? p : p.useClass;
  if (cls && getWebSocketGatewayMetadata(cls)) wsServer.registerGateway(cls);
});
server.addUpgradeHandler((req, sock) => wsServer.tryUpgrade(req, sock));
server.addShutdownHook(() => wsServer.close());
```

参考 `entry/src/main/ets/server/FireflyServer.ets` 的 `assembleFireflyServer()`。不使用 WS 的应用不依赖本包即可完全裁剪。
