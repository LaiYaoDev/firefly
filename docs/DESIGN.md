# Firefly WebServer — NestJS 风格 WebServer 技术方案

> 多包结构：`@firefly/core` / `@firefly/websocket` / `@firefly/swagger` / `@firefly/orm` / `@firefly/jwt`（hvigor HAR，位于 `packages/`）

## 1. 设计目标

在鸿蒙工程中，实现一套 **装饰器驱动、模块化、支持依赖注入** 的 HTTP 服务端框架，按 NestJS 分包方式拆分为多个 HAR 子包，可按需依赖、运行时裁剪。结构对齐 NestJS 核心范式，让开发者可以用熟悉的 `@Controller`、`@Get`、`@Injectable`、`@Module` 等装饰器快速构建 REST API。

## 2. 核心特性

| 特性 | 说明 |
|------|------|
| **装饰器路由** | `@Controller` + `@Get` / `@Post` / `@Put` / `@Delete` / `@Patch` / `@All` |
| **依赖注入 (IoC)** | `@Injectable` + `@Inject(token)`，支持 Constructor/Property 注入 |
| **模块化** | `@Module` 聚合 `controllers` 与 `providers`，支持模块导入导出 |
| **参数装饰器** | `@PathParam()`、`@Query()`、`@Body()`、`@Header()`、`@Req()`、`@Res()` |
| **中间件** | 支持全局/路径级中间件链（`(req, res, next) => void`） |
| **异常处理** | 内置 `HttpException`，自动映射为对应 HTTP 状态码与 JSON 响应 |
| **底层协议** | 基于鸿蒙 `@kit.NetworkKit` TCP Socket 手动解析 HTTP/1.1，零外部依赖 |
| **Guard** | `@UseGuards()` 权限守卫，`canActivate(context)` 返回布尔 |
| **Interceptor** | `@UseInterceptors()` 拦截器，支持洋葱模型环绕请求/响应 |
| **Pipe** | `@UsePipes()` 管道，用于参数校验与转换 |
| **静态文件服务** | `server.useStaticAssets(root, { prefix, index })` |
| **文件上传** | 支持 `multipart/form-data`，`@UploadedFile()` / `@UploadedFiles()` |

## 3. 架构设计

```
┌──────────────────────────────────────────────────────────────┐
│                         Entry (Ability)                       │
│         assembleFireflyServer(AppModule, config)               │
│         （显式接线 WebSocket 升级 + Swagger 中间件）             │
└──────────────────────────────┬───────────────────────────────┘
                               │ 依赖
        ┌──────────────────────┼──────────────────────┐
        ▼                      ▼                      ▼
┌───────────────┐    ┌──────────────────┐    ┌───────────────┐
│@firefly/websock│   │ @firefly/swagger │    │  @firefly/jwt  │
│ WS Server/协议 │   │ OpenAPI 生成 + UI│    │ sign/verify    │
└───────┬───────┘    └────────┬─────────┘    └───────┬───────┘
        └─────────────────────┼──────────────────────┘
                              ▼
                    ┌──────────────────┐
                    │  @firefly/core   │
                    │ Container/Router │
                    │ Server/HTTP 解析 │
                    └──────────────────┘
```

依赖方向单向无环：`@firefly/core ← {@firefly/websocket, @firefly/swagger, @firefly/orm, @firefly/jwt} ← entry`。
core 通过 **插件钩子**（`addUpgradeHandler` / `addShutdownHook` / `getContainer` / `getProviders` / `getMetricsCollector`）向上层开放扩展点，不反向依赖任何领域包；对应 NestJS 的 `app.useWebSocketAdapter()` / `SwaggerModule.setup()` 模式。所有装饰器元数据写入 core 导出的同一 `MetadataStorage`（WeakMap + 字符串 key），跨 HAR 共享单实例。

### 3.1 请求处理流程

```
Client Request
      │
      ▼
┌─────────────┐
│  TCP Socket │  ← @kit.NetworkKit socket.listen()
└──────┬──────┘
       │ ArrayBuffer
       ▼
┌─────────────┐
│ HttpParser  │  ← 解析 Request Line / Headers / Body
└──────┬──────┘
       │ HttpRequest 对象
       ▼
┌─────────────┐
│   Router    │  ← 按 path + method 匹配 RouteDefinition
└──────┬──────┘
       │ 命中 Controller.method
       ▼
┌─────────────┐
│ Middleware  │  ← 执行中间件链 (全局 → 路由级)
└──────┬──────┘
       │
       ▼
┌─────────────┐
│  Container  │  ← 解析 Controller/Service 依赖，调用目标方法
│  resolve()  │
└──────┬──────┘
       │ 方法返回值 / HttpException
       ▼
┌─────────────┐
│ HttpBuilder │  ← 序列化为 HTTP/1.1 响应报文
└──────┬──────┘
       │ ArrayBuffer
       ▼
┌─────────────┐
│  send()     │  ← socket.send()
└─────────────┘
```

## 4. 模块划分（多包结构）

```
packages/
├── core/                        @firefly/core —— 框架内核
│   └── src/main/ets/
│       ├── core/
│       │   ├── Types.ets                # 公共接口与类型（HTTP）
│       │   ├── MetadataStorage.ets      # 元数据存储（替代 reflect-metadata）
│       │   ├── Decorators.ets           # HTTP/DI 装饰器
│       │   ├── Container.ets            # IoC 容器与实例解析
│       │   ├── Router.ets               # 路由注册、匹配、参数提取
│       │   ├── HttpParser.ets           # HTTP 请求解析与响应构建
│       │   ├── Server.ets               # TCP Server 生命周期 + 插件钩子
│       │   ├── FileUploader.ets         # multipart/form-data 解析
│       │   ├── StaticAssets.ets         # 静态文件服务
│       │   ├── interceptors/            # LoggingInterceptor
│       │   ├── middlewares/             # CorsMiddleware
│       │   ├── pipes/                   # ValidationPipe
│       │   └── metrics/                 # MetricsCollector
│       └── common/                      # Logger / HttpException / HttpEnums
├── websocket/                   @firefly/websocket —— WebSocket 支持
│   └── src/main/ets/websocket/
│       ├── WebSocketProtocol.ets        # 握手 + 帧编解码
│       ├── WebSocketServer.ets          # 网关管理 + 消息路由
│       ├── Decorators.ets               # @WebSocketGateway / @SubscribeMessage 等
│       └── Types.ets                    # WS 类型与选项
├── swagger/                     @firefly/swagger —— Swagger 文档
│   └── src/main/ets/swagger/
│       ├── SwaggerGenerator.ets         # OpenAPI JSON 生成 + UI HTML
│       ├── SwaggerMiddleware.ets        # createSwaggerMiddleware()
│       ├── Decorators.ets               # @ApiTags 等
│       └── Types.ets                    # SwaggerOptions / Api*Metadata
├── orm/                         @firefly/orm —— ORM 数据库
│   └── src/main/ets/orm/
│       ├── Decorators.ets               # @Entity / @Column / @PrimaryKey
│       ├── DataSource.ets               # relationalStore 封装
│       ├── BaseRepository.ets           # CRUD 基础仓库
│       ├── QueryBuilder.ets             # 查询构造器
│       └── GlobalDataSource.ets         # 全局 DataSource
└── jwt/                         @firefly/jwt —— JWT 认证
    └── src/main/ets/jwt/
            ├── JwtService.ets           # sign / verify / decode
            ├── JwtGuard.ets             # JWT 权限守卫
            ├── JwtModule.ets            # 动态模块工厂
            ├── Types.ets                # JwtPayload / JwtSignOptions / JwtVerifyOptions
            └── Base64Url.ets            # Base64Url 编解码
```

> 历史说明：旧版单 HAR `httpServer/` 已拆分删除，本文件为其设计文档的延续。

## 5. 装饰器设计

### 5.1 类装饰器

```typescript
@Module({
  controllers: [UserController],
  providers: [UserService],
  imports: [],
  exports: [UserService]
})
class AppModule {}

@Controller('users')
class UserController {}

@Injectable()
class UserService {}
```

### 5.2 方法装饰器

| 装饰器 | 作用 |
|--------|------|
| `@Get(path?)` | 注册 GET 路由 |
| `@Post(path?)` | 注册 POST 路由 |
| `@Put(path?)` | 注册 PUT 路由 |
| `@Delete(path?)` | 注册 DELETE 路由 |
| `@Patch(path?)` | 注册 PATCH 路由 |
| `@All(path?)` | 匹配全部 HTTP 方法 |
| `@SubscribeMessage(event)` | WebSocket 消息订阅 |

### 5.3 元数据装饰器（Guard / Interceptor / Pipe / Swagger）

| 装饰器 | 作用 |
|--------|------|
| `@UseGuards(...guards)` | 类或方法级权限守卫 |
| `@UseInterceptors(...interceptors)` | 类或方法级拦截器 |
| `@UsePipes(...pipes)` | 类或方法级参数管道 |
| `@UseMiddleware(...middlewares)` | 类或方法级中间件 |
| `@ApiTags(tag, description?)` | Swagger 分类标签 |
| `@ApiOperation({ summary, description })` | 接口说明 |
| `@ApiResponse({ status, description, type })` | 响应描述 |
| `@ApiParam(name, description?, required?)` | 路径参数说明 |
| `@ApiQuery(name, description?, required?)` | Query 参数说明 |
| `@ApiBody(description?, type?)` | Body 说明 |
| `@ApiProperty(metadata?)` | DTO 属性说明 |
| `@Public()` | 标记公开接口，跳过 JWT 认证 |

### 5.4 参数装饰器

| 装饰器 | 注入内容 |
|--------|----------|
| `@PathParam(key?)` | URL 路径参数，如 `:id` |
| `@Query(key?)` | URL Query 参数 |
| `@Body(key?)` | 请求体（JSON 解析后） |
| `@Header(key?)` | 请求头 |
| `@ConnectedSocket()` | WebSocket 客户端实例 |
| `@MessageBody(key?)` | WebSocket 消息体 |
| `@CurrentUser()` | 当前登录用户（JWT payload） |
| `@Req()` | 完整 HttpRequest 对象 |
| `@Res()` | 完整 HttpResponse 对象（允许手动写入） |
| `@UploadedFile(fieldname?)` | 单文件上传对象 |
| `@UploadedFiles(fieldname?)` | 多文件上传对象数组 |

### 5.5 属性/参数装饰器

| 装饰器 | 作用 |
|--------|------|
| `@Inject(token)` | 在属性或构造函数参数上声明依赖 |

## 6. IoC 容器设计

由于鸿蒙 ArkTS 运行时 **不保证 `reflect-metadata` 全局可用**，框架自行维护一套元数据存储：

```typescript
// MetadataStorage.ets
const metadataMap = new WeakMap<object, Map<string, any>>();

export function defineMetadata(key: string, value: any, target: object, propertyKey?: string): void
export function getMetadata(key: string, target: object, propertyKey?: string): any
```

**依赖解析策略**：
1. `Module.providers` 中的类被注册为 Provider。
2. `@Injectable()` 标记的类可被容器实例化。
3. 若构造函数参数无类型信息，使用 `@Inject(token)` 显式指定。
4. 支持单例作用域（默认）——同一 Token 全局只实例化一次。
5. 实例化时递归解析构造函数参数，自动注入已注册 Provider。

## 7. 路由系统设计

### 7.1 路由注册

`@Controller('prefix')` 将类标记为 Controller，所有方法装饰器收集的路由前缀加上 `prefix`。

内部数据结构：

```typescript
interface RouteDefinition {
  path: string;           // 完整路径，如 /users/:id
  method: HttpMethod;     // GET / POST ...
  target: Constructor;    // Controller 类
  methodName: string;     // 方法名
  paramHandlers: ParamHandler[]; // 参数装饰器解析器列表
}
```

### 7.2 路由匹配

采用**前缀树（Trie）简化版**或**正则表**：
- 静态路径优先匹配。
- 动态段 `:id` 提取为 `params`。
- 通配符 `*` 暂不支持（可后续扩展）。

匹配成功后，将 `HttpRequest` 按 `paramHandlers` 转换为实际方法入参，再反射调用。

## 8. HTTP 协议层

### 8.1 请求解析

基于 `@kit.NetworkKit` `socket.constructTCPSocketServerInstance()`：

1. 监听 `message` 事件，获得 `ArrayBuffer`。
2. 使用 `util.TextDecoder` 解码为 UTF-8 字符串。
3. 按 `\r\n\r\n` 分割 Header 与 Body。
4. 解析请求行：`METHOD PATH PROTOCOL`。
5. 解析 Headers：`Key: Value`。
6. 若 `Content-Type: application/json`，将 Body 解析为 `object`。
7. 封装为 `HttpRequest`。

### 8.2 响应构建

```typescript
function buildHttpResponse(res: HttpResponse): ArrayBuffer {
  const statusLine = `HTTP/1.1 ${res.statusCode} ${getStatusText(res.statusCode)}\r\n`;
  const headers = Object.entries(res.headers)
    .map(([k, v]) => `${k}: ${v}`)
    .join('\r\n');
  const body = typeof res.body === 'string' ? res.body : JSON.stringify(res.body);
  const raw = `${statusLine}${headers}\r\n\r\n${body}`;
  return new util.TextEncoder().encode(raw).buffer;
}
```

支持 Keep-Alive 可选，首期默认 `Connection: close`，处理完即断开，降低复杂度。

## 9. 异常处理

框架捕获所有 Controller/Service 抛出的异常：

- 若是 `HttpException`，按异常内 `statusCode` 与 `message` 返回 JSON。
- 若是其他异常，返回 `500 Internal Server Error`，并打印错误日志。

```json
{
  "statusCode": 404,
  "message": "User not found",
  "timestamp": "2026-08-03T12:00:00.000Z"
}
```

## 10. 使用示例（entry 集成）

```typescript
// entry/src/main/ets/entryability/EntryAbility.ets
import { WebServer } from '@firefly/core';
import { assembleFireflyServer, FireflyServerConfig } from '../server/FireflyServer';
import { AppModule } from '../modules/AppModule';

export default class EntryAbility extends UIAbility {
  onCreate(): void {
    const config: FireflyServerConfig = {
      maxHeaderSize: 8 * 1024,
      maxBodySize: 1024 * 1024,
      maxRequestSize: 2 * 1024 * 1024,
    };
    // 组装 core Server 并显式接线 WebSocket 升级与 Swagger 中间件
    const server: WebServer = assembleFireflyServer(AppModule, config);
    server.use((req, res, next) => {
      Logger.info(`[${req.method}] ${req.path}`);
      next();
    });
    server.listen(8080, '0.0.0.0', () => {
      Logger.info('Server running on http://0.0.0.0:8080');
    });
  }
}
```

## 11. 扩展点

| 扩展点 | 状态 | 说明 |
|--------|------|------|
| 全局中间件 | ✅ | `server.use(middleware)` |
| 路由级中间件 | ✅ | `@UseMiddleware()` 类或方法级 |
| Guard / Interceptor / Pipe | ✅ | 完整执行链已支持 |
| 文件上传 / FormData | ✅ | `multipart/form-data` 已支持 |
| 静态文件服务 | ✅ | `app.useStaticAssets(path)` 已支持 |
| WebSocket | ✅ | `@WebSocketGateway` + `@SubscribeMessage`，支持二进制帧 |
| Swagger 文档 | ✅ | `createSwaggerMiddleware()` 中间件（@firefly/swagger） |
| ORM (SQLite) | ✅ | `@Entity` + `BaseRepository` |
| JWT 认证 | ✅ | `JwtModule` + `JwtGuard` + `@Public()` + `@CurrentUser()` |

`@UseMiddleware()` 用法示例：

```typescript
const loggerMiddleware = (req, res, next) => {
  Logger.info(`[${req.method}] ${req.path}`);
  next();
};

@Controller('users')
@UseMiddleware(loggerMiddleware)
class UserController {
  @Get('profile')
  @UseMiddleware(anotherMiddleware)
  profile() { }
}
```

执行顺序：全局中间件 → 类级中间件 → 方法级中间件 → Handler。

## 12. Guard / Interceptor / Pipe 详细设计

### 12.1 执行链顺序

框架在命中路由后，按以下顺序执行：

```
TCP Socket Message(s)
       │
       ▼
 HTTP Request Buffer  ← 支持多个 TCP message 拼接成一个完整 HTTP 请求
       │
       ▼
  HttpParser.parseRequest / tryParseRequest
       │
       ▼
Middleware Chain (全局 → 类级 → 方法级)
       │
       ▼
   Router Match
       │
       ▼
  Static Assets (若未匹配路由)
       │
       ▼
    Guards
       │  canActivate(context) 全部为 true
       ▼
  Interceptors (前置)
       │
       ▼
    Pipes
       │  transform(value, metadata) 逐参数转换
       ▼
   Handler (Controller.method)
       │
       ▼
  Interceptors (后置 / 结果包装)
       │
       ▼
  HttpBuilder → send()
       │
       ▼
  Keep-Alive / Close
```

### 12.2 Guard

```typescript
@Injectable()
export class AuthGuard implements CanActivate {
  canActivate(context: ExecutionContext): boolean {
    const token = context.request.headers['authorization'];
    return !!token;
  }
}

@Controller('users')
@UseGuards(AuthGuard)
class UserController {}
```

- `@UseGuards` 可作用于 **Controller 类** 或 **方法**。
- 类级 Guard 对所有方法生效，方法级仅对当前方法生效。
- 任一 Guard 返回 `false` 或抛出异常，即终止请求，返回 `403 Forbidden`。

### 12.3 Interceptor

```typescript
@Injectable()
export class LoggingInterceptor implements Interceptor {
  async intercept(context: ExecutionContext, next: CallHandler): Promise<any> {
    const start = Date.now();
    const result = await next.handle();
    Logger.info('Handled in %{public}dms', Date.now() - start);
    return result;
  }
}
```

- 采用 **洋葱模型**：从外到内包裹 `CallHandler`。
- 可在 `next.handle()` 前后插入逻辑（日志、缓存、事务等）。
- 支持修改返回值或替换为全新对象。

### 12.4 Pipe

```typescript
@Injectable()
export class ValidationPipe implements PipeTransform {
  transform(value: any, metadata: ArgumentMetadata): any {
    if (metadata.type === 'body' && !value) {
      throw new BadRequestException('Body required');
    }
    return value;
  }
}
```

- 作用于 **方法参数**。
- 按 `paramHandlers` 顺序，对提取出的原始值逐个调用 `transform`。
- 多个 Pipe 串行执行，前一个输出作为后一个输入。

## 13. 静态文件服务

```typescript
server.useStaticAssets(this.context.filesDir + '/static', {
  prefix: '/static',
  index: 'index.html',
  maxAge: 3600,
});
```

- 若路由未匹配，框架会自动尝试静态文件服务。
- `prefix` 为 URL 前缀；`index` 为目录默认页；`maxAge` 为 `Cache-Control` 秒数。
- 底层使用 `@kit.CoreFileKit` 的 `fileIo.readSync` 读取文件内容，直接以 `ArrayBuffer` 写入响应。

## 14. 文件上传

### 14.1 客户端示例

```http
POST /users/upload HTTP/1.1
Content-Type: multipart/form-data; boundary=----WebKitFormBoundary

------WebKitFormBoundary
Content-Disposition: form-data; name="file"; filename="avatar.png"
Content-Type: image/png

<binary data>
------WebKitFormBoundary--
```

### 14.2 服务端接收

```typescript
@Post('upload')
uploadFile(@UploadedFile('file') file?: UploadedFile): { filename: string; size: number } {
  return { filename: file.originalname, size: file.size };
}
```

- `HttpParser` 检测到 `Content-Type: multipart/form-data` 时，调用 `parseMultipart()`。
- 解析结果中 `fields` 放入 `req.body`，`files` 放入 `req.files`。
- `@UploadedFile(fieldname?)` 注入单个文件；`@UploadedFiles(fieldname?)` 注入文件数组。

## 15. WebSocket 支持

> 接线方式：WebSocket 属于 `@firefly/websocket` 包，core Server 不内置。在 entry 中创建 `WebSocketServer`、扫描 module providers 中的 Gateway 并注册 upgrade handler（见 `entry/src/main/ets/server/FireflyServer.ets` 的 `assembleFireflyServer()`）。不使用 WS 的 App 不依赖该包即可完全裁剪。

### 15.1 协议升级

框架在收到 HTTP 请求后，优先检测 `Upgrade: websocket` 头。若满足条件，执行 RFC 6455 握手：

1. 读取 `Sec-WebSocket-Key`。
2. 计算 `SHA1(key + GUID)`，Base64 编码得到 `Sec-WebSocket-Accept`。
3. 返回 `101 Switching Protocols`。
4. 后续数据按 WebSocket 帧格式解析（FIN/OPCODE/MASK/PAYLOAD）。
5. 支持分片消息重组、心跳（ping/pong）、空闲超时关闭，并在超时或断开时触发 `OnGatewayDisconnect`。

### 15.2 装饰器

| 装饰器 | 作用 |
|--------|------|
| `@WebSocketGateway(namespace?)` | 标记 WebSocket 网关类 |
| `@SubscribeMessage(event)` | 标记消息处理方法 |
| `@ConnectedSocket()` | 注入当前 WebSocketClient |
| `@MessageBody(key?)` | 注入消息体 JSON 或二进制数据 |

### 15.3 使用示例

```typescript
@WebSocketGateway('/chat')
export class ChatGateway implements OnGatewayConnection, OnGatewayDisconnect {
  handleConnection(client: WebSocketClient): void {
    client.send(JSON.stringify({ event: 'system', data: 'Welcome!' }));
  }

  handleDisconnect(client: WebSocketClient): void {
    Logger.info('client disconnected: ' + client.id);
  }

  @SubscribeMessage('send_message')
  onMessage(@ConnectedSocket() client: WebSocketClient, @MessageBody() body: any): void {
    // broadcast to all clients
  }

  @SubscribeMessage('binary')
  onBinary(@ConnectedSocket() client: WebSocketClient, @MessageBody() data: ArrayBuffer): void {
    // handle binary frame
  }
}
```

### 15.4 客户端通信格式

JSON 文本消息：

```json
{ "event": "send_message", "data": { "room": "general", "text": "hello" } }
```

二进制帧会被封装为 `{ event: "binary", data: ArrayBuffer }` 并分发给标注了 `@SubscribeMessage('binary')` 的处理方法。

## 16. Swagger 文档自动生成

### 16.1 原理

框架通过反射元数据，自动扫描所有 `@Controller` 的方法装饰器、参数装饰器以及 Swagger 专属装饰器，生成符合 OpenAPI 3.0 规范的 JSON。

### 16.2 装饰器

| 装饰器 | 作用 |
|--------|------|
| `@ApiTags(tag, description?)` | Controller 分类标签 |
| `@ApiOperation({ summary, description })` | 接口说明 |
| `@ApiResponse({ status, description, type })` | 响应描述 |
| `@ApiParam(name, description?, required?)` | 路径参数说明 |
| `@ApiQuery(name, description?, required?)` | Query 参数说明 |
| `@ApiBody(description?, type?)` | Body 说明 |
| `@ApiProperty(metadata?)` | DTO 属性说明 |

### 16.3 使用示例

```typescript
import { createSwaggerMiddleware } from '@firefly/swagger';

server.use(createSwaggerMiddleware(AppModule, '/swagger', {
  title: 'WebServer API',
  version: '1.0.0',
}));
```

- 访问 `http://<ip>:8080/swagger` 查看 Swagger UI。
- 访问 `http://<ip>:8080/swagger/json` 获取原始 OpenAPI JSON。

## 17. ORM 数据库集成

### 17.1 设计目标

基于鸿蒙 `@kit.ArkData` 的 `relationalStore`（SQLite），提供 **Entity / Repository** 模式的轻量级 ORM。

### 17.2 装饰器

| 装饰器 | 作用 |
|--------|------|
| `@Entity(tableName?)` | 标记实体类，映射数据表 |
| `@Column({ type, nullable, defaultValue })` | 标记字段，映射列 |
| `@PrimaryKey()` | 标记主键字段 |
| `@AutoIncrement()` | 标记自增主键 |

### 17.3 BaseRepository API

```typescript
class BaseRepository<T> {
  async createTable(): Promise<void>
  async save(entity: Partial<T>): Promise<number>     // 返回自增 ID
  async findById(id): Promise<T | undefined>
  async findAll(): Promise<T[]>
  async findOne(where): Promise<T | undefined>
  async find(where): Promise<T[]>
  async update(id, entity): Promise<void>
  async delete(id): Promise<void>
  async count(): Promise<number>

  // QueryBuilder 与分页
  createQueryBuilder(alias?: string): QueryBuilder<T>
  paginate(page, pageSize, where?): Promise<{ list: T[]; total: number; page: number; pageSize: number }>
  findAndCount(where?): Promise<{ list: T[]; total: number }>

  // 批量与 Upsert
  insertMany(entities: Partial<T>[]): Promise<number[]>
  updateMany(where, entity: Partial<T>): Promise<number>
  upsert(entity: Partial<T>, conflictColumns: string[]): Promise<number>
}
```

### 17.4 QueryBuilder

```typescript
const list: Product[] = await productRepository.createQueryBuilder()
  .where({ price: { $gte: 10 } })
  .andWhere({ name: { $like: '%Phone%' } })
  .orderBy('price', 'DESC')
  .limit(10)
  .offset(0)
  .getMany();
```

支持的操作符：`$gt`、`$gte`、`$lt`、`$lte`、`$ne`、`$like`、`$in`、`$between`、`$isNull`。

### 17.5 事务

```typescript
await dataSource.transaction(async (ds) => {
  const repo = new ProductRepository(ds);
  await repo.save({ name: 'A', stock: 10 });
  await repo.update(2, { stock: 5 });
});
```

### 17.6 使用示例

```typescript
@Entity('products')
export class Product {
  @PrimaryKey()
  @AutoIncrement()
  @Column({ type: 'INTEGER', nullable: false })
  id!: number;

  @Column({ type: 'TEXT', nullable: false })
  name!: string;

  @Column({ type: 'REAL', nullable: true })
  price?: number;
}

@Injectable()
export class ProductRepository extends BaseRepository<Product> {
  constructor(dataSource: DataSource) {
    super(Product, dataSource);
  }
}
```

## 18. JWT 认证

### 18.1 设计目标

基于 `@kit.CryptoArchitectureKit` 的 HMAC-SHA256 算法，手写实现 JWT 的 `sign` / `verify` / `decode`，零外部 npm 依赖。

### 18.2 核心组件

| 组件 | 说明 |
|------|------|
| `JwtService` | `sign(payload, options)` / `verify(token, options)` / `decode(token)` |
| `JwtGuard` | 全局 Guard，自动校验 `Authorization: Bearer <token>` |
| `@Public()` | 标记公开接口，跳过 JwtGuard 校验 |
| `@CurrentUser()` | 将解析后的 JWT payload 注入方法参数 |
| `createJwtModule(options)` | 动态模块工厂，配置 secret / expiresIn |

### 18.3 使用示例

```typescript
const JwtModule = createJwtModule({
  secret: 'your-secret-key',
  signOptions: { expiresIn: 3600 },
});

@Module({ imports: [JwtModule], controllers: [AuthController, UserController] })
export class AppModule {}

@Controller('auth')
export class AuthController {
  @Inject(JwtService)
  private jwtService!: JwtService;

  @Post('login')
  @Public()
  async login(@Body() body: { username: string; password: string }) {
    const token = await this.jwtService.sign({ sub: body.username }, { expiresIn: 3600 });
    return { accessToken: token };
  }
}

@Controller('users')
@UseGuards(JwtGuard)
export class UserController {
  @Get('me')
  getMe(@CurrentUser() user?: JwtPayload) {
    return user;
  }
}
```

### 18.4 规则

- `@Public()` 可作用于 **Controller 类** 或 **方法**，优先级：方法 > 类。
- `JwtGuard` 在校验通过后，将 payload 写入 `req.user`，供 `@CurrentUser()` 读取。
- 支持 `exp` / `nbf` / `iss` / `aud` 校验，支持 `clockTolerance` 时钟容差。
- `verify()` 强制校验 `alg === 'HS256'`，拒绝 `alg: none` 与算法切换攻击；`createJwtModule()` 要求 `secret` 非空。

## 19. 日志

框架内置 `Logger` 支持纯文本与 JSON 两种输出格式，并可为每个 HTTP 请求生成 `requestId` 注入日志上下文。

### 19.1 LoggerOptions

通过 `WebServerOptions.logger` 配置：

```typescript
new WebServer(AppModule, {
  logger: {
    format: 'json',
    includeTimestamp: true,
  },
});
```

- `format`: `'text'` 或 `'json'`。
- `includeTimestamp`: 是否在日志中携带 ISO 8601 时间戳。

### 19.2 请求上下文

每个进入 `WebServer` 的 HTTP 请求会自动生成 `requestId`，写入：
- `HttpRequest.requestId`
- 响应头 `X-Request-Id`
- 该请求生命周期内的所有日志

使用示例：

```typescript
Logger.info({ requestId: req.requestId }, 'Processing order');
```

### 19.3 LoggingInterceptor

框架导出 `LoggingInterceptor`，可自动记录请求方法、路径、状态码与耗时。

## 20. CORS 跨域

通过 `WebServerOptions.cors` 一键开启：

```typescript
new WebServer(AppModule, {
  cors: {
    origin: true,                       // 或 'http://localhost:8080' / ['a.com', 'b.com']
    methods: ['GET', 'POST', 'PUT', 'DELETE'],
    allowedHeaders: ['Content-Type', 'Authorization'],
    exposedHeaders: ['X-Request-Id'],
    credentials: true,
    maxAge: 86400,
  },
});
```

- `cors: true` 表示允许任意 Origin。
- 自动处理 `OPTIONS` 预检请求并返回 204。
- 普通请求自动设置 `Access-Control-Allow-Origin` 等响应头。

## 21. 指标监控

框架内置 `MetricsCollector`，并在 `WebServer` 中暴露 `/metrics` 端点，输出 Prometheus 文本格式。

### 21.1 配置

```typescript
new WebServer(AppModule, {
  metricsEnabled: true,   // 默认 true
  metricsPath: '/metrics', // 默认 /metrics
});
```

### 21.2 默认指标

| 指标 | 类型 | 说明 |
|------|------|------|
| `http_requests_total{method,status,route}` | counter | HTTP 请求总量 |
| `http_request_duration_ms_bucket{method,route,le}` | histogram | 请求耗时分布 |
| `http_errors_total{status}` | counter | 4xx/5xx 错误总量 |
| `http_overload_total` | counter | 503 过载总量 |
| `tcp_connections_total` | counter | TCP 连接总量 |
| `active_connections` | gauge | 当前活跃 TCP 连接 |
| `websocket_connections_total` | counter | WebSocket 连接总量 |
| `websocket_clients` | gauge | 当前 WebSocket 客户端数 |
| `websocket_messages_total{event}` | counter | WebSocket 消息总量 |

### 21.3 自定义指标

```typescript
import { MetricsCollector } from '@firefly/core';

const collector = new MetricsCollector();
collector.counter('custom_events_total', { type: 'login' });
```

## 22. 兼容性

- **API Level**: ArkTS, API 12+（`@kit.NetworkKit` socket server, `@kit.ArkData` relationalStore, `@kit.CryptoArchitectureKit`）
- **无外部 npm 依赖**：仅使用鸿蒙官方 Kit，HAR 可独立编译发布。
