# Changelog

## [1.0.0] - 2026-12-18

### Added

- `@firefly/websocket` 首个正式发布版本
- RFC 6455 握手与帧编解码
- `WebSocketServer`：帧大小限制（maxFrameSize）、心跳保活（heartbeatInterval）、空闲超时（idleTimeout）
- 网关装饰器：`@WebSocketGateway` / `@SubscribeMessage`
- 与 @firefly/core 插件钩子集成：`tryUpgrade` / `close`
