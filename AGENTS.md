# AGENTS.md — 鸿蒙 NestJS 风格 WebServer（多包结构）

## 项目结构

HarmonyOS ArkTS 多模块项目，构建工具为 Hvigor。框架按 NestJS 分包方式拆为多个 HAR 子包：

```
firefly/
├── entry/           # 应用入口 HAP（UIAbility + 页面 + Controller/Service/Module 示例）
├── packages/        # Firefly WebServer 框架子包（均为 HAR）
│   ├── core/        # @firefly/core —— IoC 容器、路由、HTTP 解析、Server 生命周期、插件钩子
│   ├── websocket/   # @firefly/websocket —— RFC 6455 握手 + 帧编解码 + 网关消息路由
│   ├── swagger/     # @firefly/swagger —— 基于元数据生成 OpenAPI 3.0 JSON + Swagger UI
│   ├── orm/         # @firefly/orm —— 基于 @kit.ArkData relationalStore 的 Entity/Repository 封装
│   └── jwt/         # @firefly/jwt —— HMAC-SHA256 手写 JWT sign/verify/decode
├── AppScope/        # 应用级配置
└── docs/            # DESIGN.md 等设计文档
```

- `entry` 按用到的领域直接依赖子包（`oh-package.json5` 中 `"@firefly/core": "file:../packages/core"` 等，见 entry/oh-package.json5）。
- 各子包的导出入口是各自的 `Index.ets`（`oh-package.json5` 中 `"main": "Index.ets"`）。
- 项目开启 `useNormalizedOHMUrl: true`，跨模块 import 使用包名（如 `from '@firefly/core'`），与 `oh-package.json5` 的 `name` 字段一致。
- 依赖方向单向无环：`@firefly/core ← {@firefly/websocket, @firefly/swagger, @firefly/orm, @firefly/jwt} ← entry`。core 不得依赖任何领域包。

## 构建与测试

- **构建**：在 DevEco Studio 中点击 Build，或使用 Hvigor 命令行：
  `hvigorw --mode module -p module=<name>@default -p product=default assembleHar`（子包）/
  `hvigorw --mode module -p module=entry@default -p product=default assembleHap`（应用）。
  签名需使用 DevEco 自带 JDK：`set JAVA_HOME=<DevEco>\jbr` 并将 `<DevEco>\jbr\bin` 加入 PATH。
  新增/变更依赖后先执行 `ohpm install --all`。
- **测试框架**：`@ohos/hypium`。单元测试位于各子包 `src/test/`（按领域拆分，每包一个 `List.test.ets`）。
- **运行测试**：在 DevEco Studio 的 Test 窗口对子包执行 Run Unit Tests。没有单独的 `jest`/`vitest` 命令。
- **编译顺序**：`@firefly/core` 必须先编译成功，依赖它的子包与 `entry` 才能引用。hvigor 按 oh-package.json5 依赖关系自动推导。

## 框架核心架构

| 包 | 目录 | 说明 |
|------|------|------|
| 核心 | `packages/core/src/main/ets/core/` | 装饰器、IoC 容器、路由、HTTP 解析、Server 生命周期；`common/` 为 Logger/异常/枚举 |
| WebSocket | `packages/websocket/src/main/ets/websocket/` | RFC 6455 握手 + 帧编解码 + 网关消息路由 + WS 装饰器 |
| Swagger | `packages/swagger/src/main/ets/swagger/` | 基于元数据生成 OpenAPI 3.0 JSON + Swagger UI |
| ORM | `packages/orm/src/main/ets/orm/` | 基于 `@kit.ArkData` relationalStore 的 Entity/Repository 封装 |
| JWT | `packages/jwt/src/main/ets/jwt/` | HMAC-SHA256 手写 JWT sign/verify/decode |

- 请求处理链：`Middleware → Router Match → StaticAssets → Guards → Interceptors → Pipes → Handler`。
- WebSocket 升级：entry 侧通过 `server.addUpgradeHandler()` 注册，`Upgrade: websocket` 请求先走 HTTP 解析，再交给注册的 handler（见 `entry/src/main/ets/server/FireflyServer.ets` 的 `assembleFireflyServer()`）。
- 数据库初始化：在 `EntryAbility.onCreate()` 中手动创建 `DataSource` 并调用 `setGlobalDataSource()`（@firefly/orm），再启动 `WebServer`。

## 运行时按需裁剪

不使用某领域时：从 `entry/oh-package.json5` 移除对应依赖、从 `server.config.json` 移除对应配置，并删除 `assembleFireflyServer()` 中对应接线代码段（WS / Swagger 各有独立注释段落）。core 的 `WebServer` 通过插件钩子扩展：

```ts
server.addUpgradeHandler((req, socket) => wsServer.tryUpgrade(req, socket)); // WebSocket
server.addShutdownHook(() => wsServer.close());
server.use(createSwaggerMiddleware(AppModule, '/swagger', options));          // Swagger
server.getContainer() / getProviders() / getMetricsCollector() / isMetricsEnabled()
```

## 安全配置（Phase 1 已加固）

### WebServer 请求限制
`WebServer`（@firefly/core）构造函数支持 `WebServerOptions`：

```ts
new WebServer(AppModule, {
  maxHeaderSize: 8 * 1024,     // 默认 8KB，超限返回 431
  maxBodySize: 1024 * 1024,    // 默认 1MB，超限返回 413
  maxRequestSize: 2 * 1024 * 1024, // 默认 2MB，超限直接关闭连接
})
```

### JWT 安全
- `JwtService.verify()` 强制校验 header.alg === `'HS256'`，拒绝 `alg: none` 与算法切换攻击。
- `createJwtModule({ secret: '...' })` 要求 secret 非空。
- `JwtGuard` 移除空 secret 兜底，依赖容器注入 `JwtService`。

### WebSocket 安全
`WebSocketServer`（@firefly/websocket）构造函数支持 `WebSocketServerOptions`：

```ts
new WebSocketServer({
  maxFrameSize: 1024 * 1024,  // 默认 1MB，超限关闭（code 1009）
  heartbeatInterval: 30000,   // 默认 30s，自动发送 ping
  idleTimeout: 120000,        // 默认 120s，空闲超时关闭
})
```

- 客户端 ID 改用 `@kit.CryptoArchitectureKit` 安全随机数。
- HTTP 升级完成后移除原 HTTP `message` 监听器（如 socket 实现支持 `off`）。

### 路由安全
- 路径段中的正则特殊字符已自动转义，避免 ReDoS / 匹配异常。
- `decodeURIComponent` 失败返回 400 `BadRequestException`。
- 路径存在但方法不匹配时返回 405 Method Not Allowed 并带 `Allow` 头。

### IoC 容器
- 构造函数支持最多 10 个参数（原实现 6 个以上静默截断）。
- 新增循环依赖检测，检测到循环时抛出明确错误。

## ArkTS 编码约束（已强制执行）

- **禁止 `any`**：统一使用 `ESObject`。
- **禁止 `symbol`**：元数据 key 使用 `string`。
- **禁止交叉类型 `&`**：装饰器返回类型不交叉，直接去掉返回类型注解让编译器推断。
- 参数注入使用 `@PathParam()` 而非 `@Param()`（后者与鸿蒙 ArkTS 内置装饰器冲突）。
- 装饰器使用自建 `MetadataStorage`（WeakMap）替代 `reflect-metadata`，因为 ArkTS 不保证 `design:paramtypes` 可用。元数据 key 为全局共享字符串（如 `'params:metadata'`、`'jwt:public'`、`'swagger:operation'`、`'ws:gateway'`），跨包装饰器读写同一 core `MetadataStorage` 实例。

## 常见修改路径

| 场景 | 修改位置 |
|------|---------|
| 新增 HTTP 接口 | 在 `entry/src/main/ets/controllers/` 新建 Controller，并在 `modules/AppModule.ets` 注册 |
| 新增 HTTP/DI 装饰器 | `packages/core/src/main/ets/core/Decorators.ets` |
| 新增 WS 装饰器 | `packages/websocket/src/main/ets/websocket/Decorators.ets` |
| 新增 Api 装饰器 | `packages/swagger/src/main/ets/swagger/Decorators.ets` |
| 新增路由级中间件 | core 的 `@UseMiddleware()`（`Decorators.ets`）|
| 修改请求处理链 / 日志 / 指标 | `packages/core/src/main/ets/core/Server.ets` / `common/Logger.ets` / `core/metrics/MetricsCollector.ets` |
| 新增 CORS 配置 | `WebServerOptions.cors` 或 `packages/core/src/main/ets/core/middlewares/CorsMiddleware.ets` |
| 新增自定义指标 | `packages/core/src/main/ets/core/metrics/MetricsCollector.ets` |
| 新增 WebSocket 事件 | 新建 Gateway 类，标注 `@WebSocketGateway` + `@SubscribeMessage`（@firefly/websocket） |
| 新增数据库实体 | 在 `entry/src/main/ets/entities/` 用 `@Entity` / `@Column` / `@PrimaryKey` 定义（@firefly/orm） |
| 新增复杂查询 / 分页 | `packages/orm/src/main/ets/orm/QueryBuilder.ets` |
| 新增事务 / 批量操作 | `packages/orm/src/main/ets/orm/DataSource.ets` + `BaseRepository.ets` |
| 修改 Swagger 生成 | `packages/swagger/src/main/ets/swagger/SwaggerGenerator.ets` |
| 修改 JWT 逻辑 | `packages/jwt/src/main/ets/jwt/JwtService.ets` |
| 修改子包导出 API | 各包 `Index.ets` |
| 修改服务端配置 | `entry/src/main/resources/rawfile/server.config.json` |
| 修改 WS/Swagger 接线 | `entry/src/main/ets/server/FireflyServer.ets` |

## 依赖与 Kit 版本

- **API 级别**：API 12+（`targetSdkVersion: 6.0.2(22)`）
- **关键 Kit**：
  - `@kit.NetworkKit` — TCP Socket Server（HTTP 底层）
  - `@kit.ArkData` — `relationalStore`（SQLite ORM）
  - `@kit.CryptoArchitectureKit` — HMAC-SHA256（JWT 签名）、SHA-1（WS 握手）
  - `@kit.CoreFileKit` — 静态文件读取
  - `@kit.AbilityKit` / `@kit.ArkUI` — Ability 生命周期与 UI
- 测试依赖：`@ohos/hypium`（单元测试）、`@ohos/hamock`（Mock）。

## 发布到 OpenHarmony 三方库中心仓（ohpm）

各子包（`packages/*`）按中心仓规范整理，发布前请确认：

### 包内容规范（中心仓强制要求）

每个子包根目录必须包含 4 个文件，缺失会导致上架审核失败：

| 文件 | 要求 |
|------|------|
| `oh-package.json5` | 必填字段：`name`、`version`、`main`、`license`（SPDX 标识，如 `Apache-2.0`） |
| `README.md` | 非空，描述库功能与用法 |
| `CHANGELOG.md` | 非空，且必须记录当前发布版本的变更内容 |
| `LICENSE` | 非空 |

### 依赖规范

- 发布包内的 `oh-package.json5` **禁止 `file:` 依赖**，子包间依赖一律使用 semver（如 `"@firefly/core": "^1.0.0"`）。
- 本地开发通过**工程级** `oh-package.json5` 的 `overrides` 字段将 `@firefly/*` 重定向到本地路径（`file:packages/xxx`），发布行为不影响包内依赖声明。
- 工程级 `overrides` 需要 **OHPM 5.0.0+**（DevEco Studio 5.0+ 内置）。旧版 ohpm 不支持时，需临时将子包依赖改回 `file:` 形式构建，发布前再改回 semver。
- `name` 规范：`@group/packagename`，group 小写字母开头；packagename 不得以 `.`、`-`、`_` 结尾。`@firefly/*` 命名已合规。

### 发布流程

1. 在 [OpenHarmony 三方库中心仓](https://ohpm.openharmony.cn) 注册账号并完成认证。
2. 生成发布密钥并配置 ohpmrc：
   ```bash
   ssh-keygen -m PEM -t RSA -b 4096 -f ~/.ssh_ohpm/mykey
   ohpm config set key_path ~/.ssh_ohpm/mykey
   # 将公钥上传至中心仓「认证管理」，并配置 publish_registry / 发布码
   ```
3. 修改子包依赖为 semver 并执行 `ohpm install --all` 刷新 oh_modules。
4. 按依赖顺序构建 HAR：**先 `@firefly/core`，再 websocket / swagger / orm / jwt**：
   ```bash
   hvigorw --mode module -p module=core@default -p product=default assembleHar
   hvigorw --mode module -p module=websocket@default -p product=default assembleHar
   # ... 其余子包同理
   ```
5. 发布（名称+版本一旦被占用不可复用，请谨慎定版本号）：
   ```bash
   ohpm publish <har 路径>
   ```
6. 中心仓审核通过后包才可被搜索安装。后续版本升级需同步更新 `version` 与 `CHANGELOG.md`。

## 设计文档

`docs/DESIGN.md` 包含完整的框架架构图、请求处理流程、装饰器设计、执行链顺序和扩展点说明。修改框架行为前应先查阅。
