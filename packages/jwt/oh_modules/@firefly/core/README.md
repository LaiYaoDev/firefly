# @firefly/core

Firefly WebServer 框架核心（HAR）。提供装饰器驱动的 HTTP 服务端运行时，对齐 NestJS 核心范式。

## 安装

```bash
ohpm i @firefly/core
```

## 内容

- **IoC 容器**：`Container`，`@Injectable` / `@Inject(token)`，支持 Constructor/Property 注入与循环依赖检测
- **路由**：`Router`，`@Controller` + `@Get` / `@Post` / `@Put` / `@Delete` / `@Patch` / `@All`
- **参数装饰器**：`@PathParam()` `@Query()` `@Body()` `@Header()` `@Req()` `@Res()` `@UploadedFile()` `@UploadedFiles()`
- **执行链扩展**：`@UseGuards()` `@UseInterceptors()` `@UsePipes()` `@UseMiddleware()` `@Public()` `@CurrentUser()`
- **HTTP 协议层**：`HttpParser`（HTTP/1.1 解析/响应构建）、`StaticAssets`、`parseMultipart`
- **Server**：`WebServer`（基于 `@kit.NetworkKit` TCP Socket），内置 CORS、metrics、请求限制
- **插件钩子**：`addUpgradeHandler` / `addShutdownHook` / `getContainer` / `getProviders` / `getMetricsCollector`，供上层包（WebSocket / Swagger）接入而不产生反向依赖
- **common**：`Logger`、`HttpException` 体系、`HttpMethod`/`HttpStatusCode` 枚举
- **元数据**：`MetadataStorage`（WeakMap，替代 reflect-metadata），所有装饰器共享同一实例

## 用法

```ts
import { WebServer, Controller, Get, Injectable, Module } from '@firefly/core';

const server = new WebServer(AppModule, { port: 8080 });
server.use((req, res, next) => { next(); });
await server.listen();
```

WebSocket / Swagger / ORM / JWT 分别为独立包：`@firefly/websocket`、`@firefly/swagger`、`@firefly/orm`、`@firefly/jwt`。
