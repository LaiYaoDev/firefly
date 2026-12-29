# Changelog

## [1.0.1] - 2026-12-18

### Changed

- 依赖 `@firefly/core` 升级至 ^1.0.1（`^1.0.0` 声明已兼容，无需变更）
- 兼容 API 11 工程环境

## [1.0.0] - 2026-12-18

### Added

- `@firefly/swagger` 首个正式发布版本
- 基于装饰器元数据生成 OpenAPI 3.0 文档（SwaggerGenerator）
- Swagger UI 中间件：`createSwaggerMiddleware`
- Api 装饰器：Operation / Parameter 等 Swagger 元数据标注
