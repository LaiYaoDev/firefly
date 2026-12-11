import { Constructor, WebServer, WebServerOptions, HttpRequest } from '@firefly/core';
import { socket } from '@kit.NetworkKit';
import { WebSocketServer, WebSocketServerOptions, getWebSocketGatewayMetadata } from '@firefly/websocket';
import { createSwaggerMiddleware, SwaggerOptions } from '@firefly/swagger';

/**
 * entry 级 Server 配置 = core WebServerOptions + 可选的 WebSocket / Swagger 配置。
 * 不需要某领域时：删除对应依赖、配置字段与 assembleFireflyServer 中的接线代码即可。
 */
export interface FireflyServerConfig extends WebServerOptions {
  swaggerPath?: string;
  swaggerOptions?: SwaggerOptions;
  webSocketOptions?: WebSocketServerOptions;
}

/**
 * 组装 WebServer：创建 core Server 并显式接线 WebSocket 升级与 Swagger 中间件。
 * 对应 NestJS 的 app.useWebSocketAdapter() / SwaggerModule.setup() 模式。
 */
export function assembleFireflyServer(module: Constructor, config: FireflyServerConfig): WebServer {
  const server: WebServer = new WebServer(module, config);

  // ===== WebSocket（@firefly/websocket）=====
  const wsServer: WebSocketServer = new WebSocketServer(config.webSocketOptions);
  wsServer.setContainer(server.getContainer());
  wsServer.setMetricsCollector(server.getMetricsCollector(), server.isMetricsEnabled());
  const providers: (Constructor | ESObject)[] = server.getProviders();
  for (let i = 0; i < providers.length; i++) {
    const p: Constructor | ESObject = providers[i];
    let cls: Constructor | undefined;
    if (typeof p === 'function') {
      cls = p as Constructor;
    } else {
      cls = (p as ESObject).useClass as Constructor;
    }
    if (cls && getWebSocketGatewayMetadata(cls)) {
      wsServer.registerGateway(cls);
    }
  }
  server.addUpgradeHandler((req: HttpRequest, clientSocket: socket.TCPSocketConnection) => wsServer.tryUpgrade(req, clientSocket));
  server.addShutdownHook(() => {
    wsServer.close();
  });

  // ===== Swagger（@firefly/swagger）=====
  if (config.swaggerPath) {
    server.use(createSwaggerMiddleware(module, config.swaggerPath, config.swaggerOptions));
  }

  return server;
}
