# Firefly —— 鸿蒙 NestJS 风格 WebServer 框架

Firefly 是一套基于 **HarmonyOS ArkTS / API 12+** 的 NestJS 风格 WebServer 框架，参考 NestJS 的装饰器与 IoC 架构，按领域拆分为多个 HAR 子包，可基于 `@kit.NetworkKit` TCP Socket 在鸿蒙设备上直接运行 HTTP / WebSocket 服务，并内置 Swagger 文档、ORM、JWT 鉴权等能力。

## ✨ 核心特性

- **装饰器驱动开发**：`@Controller` / `@Get` / `@Post` / `@Injectable` / `@Module` 等，风格与 NestJS 一致
- **IoC 依赖注入容器**：支持构造函数注入（最多 10 个参数）、循环依赖检测
- **完整请求处理链**：`Middleware → Router Match → StaticAssets → Guards → Interceptors → Pipes → Handler`
- **WebSocket 网关**：RFC 6455 握手 + 帧编解码 + `@WebSocketGateway` / `@SubscribeMessage`
- **OpenAPI 3.0 + Swagger UI**：基于装饰器元数据自动生成接口文档
- **ORM 封装**：基于 `@kit.ArkData relationalStore`，提供 Entity / Repository / QueryBuilder / 事务
- **JWT 鉴权**：HMAC-SHA256 手写实现，强制校验 `alg: HS256`，防算法切换攻击
- **安全加固**：请求大小限制（431/413）、CORS 配置、路径转义防 ReDoS、安全随机数、心跳与空闲超时
- **可观测性**：结构化 JSON 日志、内置 Metrics 指标（`/metrics`）、请求 ID 追踪

## 📁 项目结构

```
firefly/
├── entry/                  # 应用入口 HAP（UIAbility + 页面 + 示例业务代码）
│   └── src/main/ets/
│       ├── controllers/    # AuthController / UserController / ProductController
│       ├── services/       # 业务服务（如 UserService）
│       ├── repositories/   # 数据访问层（如 ProductRepository）
│       ├── entities/       # ORM 实体（如 Product）
│       ├── gateways/       # WebSocket 网关（如 ChatGateway）
│       ├── modules/        # AppModule 模块装配
│       ├── server/         # FireflyServer：框架接线与启动
│       └── pages/          # UI 页面
├── packages/               # Firefly 框架子包（均为 HAR）
│   ├── core/               # @firefly/core      —— IoC、路由、HTTP 解析、Server 生命周期
│   ├── websocket/          # @firefly/websocket —— RFC 6455 + 网关消息路由
│   ├── swagger/            # @firefly/swagger   —— OpenAPI 3.0 生成 + Swagger UI
│   ├── orm/                # @firefly/orm       —— relationalStore ORM 封装
│   └── jwt/                # @firefly/jwt       —— JWT sign/verify/decode
├── AppScope/               # 应用级配置
└── docs/DESIGN.md          # 完整架构设计文档
```

**依赖方向**（单向无环）：

```
@firefly/core ← {@firefly/websocket, @firefly/swagger, @firefly/orm, @firefly/jwt} ← entry
```

## 🚀 快速开始

### 构建

在 DevEco Studio 中点击 Build，或使用 Hvigor 命令行（签名需使用 DevEco 自带 JDK）：

```bash
# 构建子包（示例：core）
hvigorw --mode module -p module=core@default -p product=default assembleHar

# 构建应用
hvigorw --mode module -p module=entry@default -p product=default assembleHap
```

新增/变更依赖后先执行 `ohpm install --all`。`@firefly/core` 必须先编译成功。

### 运行测试

单元测试基于 `@ohos/hypium`，位于各子包 `src/test/`。在 DevEco Studio 的 **Test** 窗口对子包执行 *Run Unit Tests*。

## 🧩 使用示例

### Controller + Service

```ts
@Controller('/users')
export class UserController {
  constructor(private readonly userService: UserService) {}

  @Get('/:id')
  async getUser(@PathParam('id') id: string) {
    return this.userService.findById(id);
  }
}
```

### 模块装配

```ts
@Module({
  controllers: [UserController],
  providers: [UserService],
})
export class AppModule {}
```

### 启动 Server

```ts
// entry/src/main/ets/server/FireflyServer.ets
const server = new WebServer(AppModule, {
  maxHeaderSize: 8 * 1024,
  maxBodySize: 1024 * 1024,
  maxRequestSize: 2 * 1024 * 1024,
});
server.addUpgradeHandler((req, socket) => wsServer.tryUpgrade(req, socket));
server.listen(8090);
```

### WebSocket 网关

```ts
@WebSocketGateway()
export class ChatGateway {
  @SubscribeMessage('chat')
  handleChat(client: WebSocketClient, data: ESObject): void {
    client.send(JSON.stringify({ event: 'chat', data }));
  }
}
```

## ⚙️ 服务端配置

配置位于 `entry/src/main/resources/rawfile/server.config.json`，支持端口、静态资源根目录、CORS、Swagger、WebSocket 限制、日志与指标开关等。运行时按需裁剪：从 `entry/oh-package.json5` 移除对应依赖、删除 `assembleFireflyServer()` 中对应接线代码段即可。

| 端点 | 说明 |
|------|------|
| `:8090/` | 静态资源（默认 `index.html`） |
| `:8090/swagger` | Swagger UI 接口文档 |
| `:8090/metrics` | 运行指标（可配置开关与路径） |

## 🔒 安全说明

- 请求头/请求体/总大小超限分别返回 `431` / `413` / 关闭连接
- JWT 强制 `HS256`，拒绝 `alg: none` 与 secret 为空
- WebSocket 帧大小限制（超限 code 1009）、心跳保活、空闲超时
- 路由正则特殊字符自动转义；路径解码失败返回 400；方法不匹配返回 405 及 `Allow` 头

## 📐 ArkTS 编码约束

- 禁止 `any`，统一使用 `ESObject`
- 禁止 `symbol`，元数据 key 使用 `string`
- 禁止交叉类型 `&`
- 参数注入使用 `@PathParam()`（`@Param()` 与鸿蒙内置装饰器冲突）
- 元数据基于自建 `MetadataStorage`（WeakMap），跨包共享同一实例

## 📚 文档

- 详细架构图、请求处理流程与扩展点说明见 [docs/DESIGN.md](docs/DESIGN.md)
- 开发者协作指南见 [AGENTS.md](AGENTS.md)
