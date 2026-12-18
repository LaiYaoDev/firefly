# Changelog

## [1.0.0] - 2026-12-18

### Added

- `@firefly/jwt` 首个正式发布版本
- HMAC-SHA256 JWT sign / verify / decode 手写实现
- 安全加固：强制校验 header.alg === 'HS256'，拒绝 alg:none 与算法切换攻击
- `createJwtModule({ secret })`：secret 非空校验
- `JwtGuard`：基于容器注入的鉴权守卫
