# httpServer HAR 拆分规划（NestJS 风格多包）

## Context（背景与目标）

当前 `httpServer` 单一 HAR 包含 7 个领域（core / common / jwt / orm / swagger / websocket / components），30 个 ets 约 180KB。问题：任何应用都全量编译进所有领域代码（HAR abc 产物 ~450KB），无法按需裁剪；增量编译粒度粗；架构与 NestJS 分包模式不对齐。

**已确认的决策**：
1. 包名用 scope 风格：`@firefly/core`、`@firefly/websocket`、`@firefly/swagger`、`@firefly/orm`、`@firefly/jwt`
2. 子包放仓库根 `packages/`，迁移完成后**删除 `httpServer/` 目录**
3. `common`（Logger / HttpException / HttpEnums）**并入 `@firefly/core`**
4. 运行时按需裁剪：**不保留全量 re-export 门面包**，entry 按用到的领域直接依赖对应子包；WebSocket / Swagger 改为 entry 显式注册（对应 NestJS 的 `app.useWebSocketAdapter()` / `SwaggerModule.setup()`）

## 现状依赖分析

```
common   ← 无内部依赖
core     ← 依赖 common；⚠️ Server.ets 直接 import WebSocketServer + SwaggerGenerator（双向耦合，必须打破）
websocket ← 依赖 core（Types / Container / Decorators / metrics）+ common
swagger   ← 依赖 core（Types / Decorators / MetadataStorage）+ common
orm / jwt ← 依赖 core + common
entry     ← 只 import 'httpserver'
```

元数据共享无问题：所有装饰器写入 core 导出的同一 `MetadataStorage`（WeakMap + 字符串 key），跨 HAR 经 `@firefly/core` 共享单实例。

## 目标包结构

```
packages/
├── core/          @firefly/core      # common/* + core/*（去 ws/swagger 化）
│                                     #   Container, Router, HttpParser, MetadataStorage, HTTP装饰器,
│                                     #   Types(仅HTTP), StaticAssets, FileUploader, CorsMiddleware,
│                                     #   ValidationPipe, LoggingInterceptor, MetricsCollector, WebServer
├── websocket/     @firefly/websocket # WebSocketServer, WebSocketProtocol,
│                                     #   + 从 core 迁入的 WS装饰器与 WS 类型
├── swagger/       @firefly/swagger   # SwaggerGenerator + 从 core 迁入的 Api* 装饰器与类型
├── orm/           @firefly/orm       # 现有 orm/ 原样搬迁（仅改 import 来源）
└── jwt/           @firefly/jwt       # 现有 jwt/ 原样搬迁（仅改 import 来源）+ 从 core 迁入的 Jwt 类型
```

依赖方向：`@firefly/core ← {@firefly/websocket, @firefly/swagger, @firefly/orm, @firefly/jwt} ← entry`，单向无环。

每个包工程文件：`oh-package.json5`（name 为 scope 名，main: Index.ets）、`hvigorfile.ts`（harTasks，复制现有）、`build-profile.json5`（复制现有）、`Index.ets`（本包导出）。

## 核心改造：`@firefly/core` 的 WebServer 插件化

`core/Server.ets` 删除对 websocket / swagger 的全部 import 及 `setupSwagger()`、`wsServer` 字段；新增公开钩子：

```ts
// WebServer 新增 API
addUpgradeHandler(handler: (req: HttpRequest, clientSocket: socket.TCPSocketConnection) => Promise<boolean>): void
addShutdownHook(cb: () => void): void            // close() 时依次调用
getContainer(): Container
getProviders(): (Constructor | ESObject)[]        // 模块 providers（含 useClass 解包）
getMetricsCollector(): MetricsCollector
isMetricsEnabled(): boolean
```

`WebServerOptions`（core 版）移除 `swaggerPath / swaggerOptions / webSocketOptions` 字段。

## WebSocket / Swagger 显式注册（entry 侧新模式）

```ts
// @firefly/websocket 导出（装饰器从 core 迁入）
export function createWebSocketUpgrade(wsOptions?: WebSocketServerOptions): WebSocketServer

// @firefly/swagger 新增中间件工厂
export function createSwaggerMiddleware(module: Constructor, path: string, options?: SwaggerOptions): MiddlewareFunction
```

entry `EntryAbility.startWebServer()` 变为：

```ts
const server = new WebServer(AppModule, coreOptions);           // @firefly/core
const wsServer = new WebSocketServer(config.webSocketOptions);  // @firefly/websocket
wsServer.setContainer(server.getContainer());
wsServer.setMetricsCollector(server.getMetricsCollector(), server.isMetricsEnabled());
server.getProviders().forEach(p => {                            // gateway 扫描上移到 entry
  const cls = typeof p === 'function' ? p : p.useClass;
  if (cls && getWebSocketGatewayMetadata(cls)) wsServer.registerGateway(cls);
});
server.addUpgradeHandler((req, sock) => wsServer.tryUpgrade(req, sock));
server.addShutdownHook(() => wsServer.close());
server.use(createSwaggerMiddleware(AppModule, config.swaggerPath, config.swaggerOptions)); // @firefly/swagger
```

## 装饰器与类型迁移明细

| 迁移项 | 从 | 到 |
|---|---|---|
| WebSocketGateway / SubscribeMessage / ConnectedSocket / MessageBody / getWebSocketGatewayMetadata / getWsRoutes | core/Decorators.ets | @firefly/websocket |
| ApiTags / ApiOperation / ApiResponse / ApiProperty / ApiParam / ApiQuery / ApiBody + Api*Metadata | core/Decorators.ets + core/Types | @firefly/swagger |
| WsMessage / WebSocketClient / WebSocketGatewayMetadata / OnGatewayConnection / OnGatewayDisconnect / WebSocketServerOptions | core/Types | @firefly/websocket |
| SwaggerOptions | core/Types | @firefly/swagger |
| JwtPayload / JwtSignOptions / JwtVerifyOptions | core/Types | @firefly/jwt |
| SwaggerGenerator 的 import、WebSocketServer 的 import | core | 各自包内反向依赖，消除 core→上层的引用 |

跨包 import 统一用包名（`import { Injectable } from '@firefly/core'`），包内文件间仍用相对路径。

## entry 改造点

- `entry/oh-package.json5`：`"httpserver": "file:../httpServer"` → 按用到的领域加 `"@firefly/core": "file:../packages/core"` 等 5 个（或裁剪后更少）
- 全部 `from 'httpserver'` 按域改写：HTTP 装饰器/类型→`@firefly/core`，WS→`@firefly/websocket`，Api*→`@firefly/swagger`，ORM→`@firefly/orm`，JWT→`@firefly/jwt`
- `EntryAbility.ets`：按上节模式接线 ws / swagger / metrics
- `server.config.json` 字段保持不变，仅消费方改变
- 裁剪路径：不使用 WS 的 App 只需不依赖 `@firefly/websocket`、不执行那段接线代码即可

## 清理项

- `httpServer/src/main/ets/components/MainPage.ets`：模板示例页（Hello World），entry 未引用 → **删除**（连同 httpServer resources）
- 根 `build-profile.json5` modules：`httpServer` → 5 个新包
- `httpServer/DESIGN.md`、`AGENTS.md`：重写架构/构建说明；各新包补简短 README

## Files to modify / create（汇总）

新增：`packages/{core,websocket,swagger,orm,jwt}/{oh-package.json5,hvigorfile.ts,build-profile.json5,Index.ets}` + 迁移的 30 个源文件 + 拆分后的测试
修改：`entry/oh-package.json5`、`entry/src/main/ets/**/*`（import 来源与 EntryAbility 接线）、根 `build-profile.json5`、`AGENTS.md`
删除：`httpServer/`（整目录）

## Steps（实施清单）

- [x] **Step 0 验证 spike**：创建最小的 `packages/core`（空 Index.ets + scope 包名），DevEco 构建确认 hvigor/ohpm 接受 `@firefly/core` 命名（不支持则回退扁平名 `firefly-core`，仅改 name 字段）
- [x] **Step 1 `@firefly/core`**：搬迁 `common/*`、`core/*`；从 Decorators.ets / Types.ets 剥离 WS / Swagger / JWT 部分；WebServer 插件化改造（新增钩子、删 ws/swagger 引用）
- [x] **Step 2 `@firefly/websocket`**：搬迁 websocket/* + WS 装饰器 + WS 类型；import 改指 `@firefly/core`
- [x] **Step 3 `@firefly/swagger`**：搬迁 swagger/* + Api 装饰器 + Api/SwaggerOptions 类型；新增 `createSwaggerMiddleware`
- [x] **Step 4 `@firefly/orm` / `@firefly/jwt`**：搬迁并改 import；Jwt 类型从 core/Types 迁入 jwt 包
- [x] **Step 5 entry 迁移**：oh-package.json5 依赖、全部 import 改写、EntryAbility 接线 ws/swagger、删除对 MainPage 的导出引用
- [x] **Step 6 测试迁移**：11 个 hypium 测试按领域拆入各包 `src/test/`，import 改为包内相对路径，每包一个 List.test.ets
- [x] **Step 7 工程收尾**：根 build-profile.json5 modules 更新；构建全量验证通过后删除 `httpServer/`；更新 AGENTS.md / DESIGN.md / 各包 README

## 建议实施顺序与提交策略

按 Step 0→7 顺序，每步一个提交（Step 5/7 改动面大需全量回归）。Step 1-4 期间 entry 暂时无法编译属预期，Step 5 完成后恢复。

## Verification

- [x] Step 0：空 `@firefly/core` HAR 编译通过（scope 命名验证）
- [x] 各子包独立 Build HAR 通过
- [ ] entry 全量构建通过，真机/模拟器运行验证：
  - [ ] HTTP 路由 + 参数/Body + 静态资源 + CORS
  - [ ] JWT 登录鉴权（`/auth` 流程）
  - [ ] Swagger UI 与 `/swagger/json` 可访问
  - [ ] WebSocket 聊天网关收发正常
  - [ ] ORM CRUD（Product 接口）
  - [ ] metrics 端点 `/metrics`
- [ ] 各包 hypium 单元测试全部通过
- [x] 裁剪验证：从 entry 移除 `@firefly/websocket` 依赖及接线代码后构建成功且体积下降（抽样对比 entry 包体 abc）
