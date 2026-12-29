# Changelog

## [1.0.1] - 2026-12-18

### Changed

- 兼容 API 11：最低支持版本从 API 12 降至 API 11
- `util.TextDecoder.decodeToString()` 替换为 API 11 可用的 `decode()`（WebSocketServer 文本消息解码）

## [1.0.0] - 2026-12-18

### Added

- `@firefly/websocket` 首个正式发布版本
- RFC 6455 握手与帧编解码
- `WebSocketServer`：帧大小限制（maxFrameSize）、心跳保活（heartbeatInterval）、空闲超时（idleTimeout）
- 网关装饰器：`@WebSocketGateway` / `@SubscribeMessage`
- 与 @firefly/core 插件钩子集成：`tryUpgrade` / `close`
