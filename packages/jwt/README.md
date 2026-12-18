# @firefly/jwt

Firefly WebServer 的 JWT 模块（HAR），HMAC-SHA256 手写实现，零外部依赖。

## 安装

```bash
ohpm i @firefly/jwt
```

## 内容

- **JwtService**：`sign(payload, options?)` / `verify(token, options?)` / `decode(token)`；强制校验 `alg === 'HS256'`，拒绝 `alg: none` 与算法切换攻击
- **JwtGuard**：Guard 实现，配合 `@Public()` 跳过鉴权、`@CurrentUser()` 注入解析后的 payload
- **动态模块**：`createJwtModule({ secret, signOptions? })`，secret 非空校验
- **Base64Url 工具**：`base64UrlEncode` / `base64UrlDecode`（含 Buffer 变体）
- **类型**：`JwtPayload` / `JwtSignOptions` / `JwtVerifyOptions`

## 用法

```ts
import { createJwtModule, JwtGuard, JwtService } from '@firefly/jwt';
import { Module } from '@firefly/core';

const JwtModule = createJwtModule({
  secret: 'your-secret',
  signOptions: { expiresIn: 3600 },
});

@Module({ imports: [JwtModule], controllers: [...] })
export class AppModule {}
```

`@Public()` / `@CurrentUser()` / `isPublic` 由本包从 `@firefly/core` 再导出（同一元数据来源）。
