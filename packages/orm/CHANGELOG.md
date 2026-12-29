# Changelog

## [1.0.1] - 2026-12-18

### Changed

- 依赖 `@firefly/core` 升级至 ^1.0.1（`^1.0.0` 声明已兼容，无需变更）
- 兼容 API 11 工程环境

## [1.0.0] - 2026-12-18

### Added

- `@firefly/orm` 首个正式发布版本
- 实体定义装饰器：`@Entity` / `@Column` / `@PrimaryKey`
- BaseRepository：CRUD 封装
- QueryBuilder：复杂查询与分页
- DataSource：数据库初始化、事务与批量操作，基于 `@kit.ArkData relationalStore`
