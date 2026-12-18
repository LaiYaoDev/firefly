# Changelog

## [1.0.0] - 2026-12-18

### Added

- `@firefly/core` 首个正式发布版本
- IoC 容器：Constructor/Property 注入，循环依赖检测
- 路由系统：`@Controller` + HTTP 方法装饰器 + 参数装饰器
- HTTP/1.1 解析与响应构建（HttpParser）、静态资源服务（StaticAssets）、multipart 解析
- `WebServer`：基于 `@kit.NetworkKit` TCP Socket，内置 CORS、请求大小限制（maxHeaderSize/maxBodySize/maxRequestSize）、Metrics 采集
- 执行链扩展：Guards / Interceptors / Pipes / Middleware
- 插件钩子：addUpgradeHandler / addShutdownHook / getContainer 等
- common：Logger、HttpException 体系、HttpMethod/HttpStatusCode 枚举
