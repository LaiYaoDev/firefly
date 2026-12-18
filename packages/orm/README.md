# @firefly/orm

Firefly WebServer 的 ORM 模块（HAR），基于 `@kit.ArkData` 的 `relationalStore`（SQLite），提供 Entity / Repository 模式。

## 安装

```bash
ohpm i @firefly/orm
```

## 内容

- **装饰器**：`@Entity(tableName)`、`@Column(options?)`、`@PrimaryKey()`、`@AutoIncrement()`
- **数据源**：`DataSource` — 初始化数据库、管理 `relationalStore.RdbStore`
- **仓库**：`BaseRepository<T>` — CRUD、`findById`、分页等
- **查询构造器**：`QueryBuilder` + `WhereCondition`，支持复杂条件与分页
- **全局数据源**：`setGlobalDataSource()` / `getGlobalDataSource()`

## 用法

```ts
import { Entity, Column, PrimaryKey, DataSource, BaseRepository, setGlobalDataSource } from '@firefly/orm';

@Entity('products')
export class Product {
  @PrimaryKey()
  @AutoIncrement()
  @Column({ name: 'id', type: 'INTEGER' })
  id: number = 0;

  @Column({ name: 'name', type: 'TEXT' })
  name: string = '';
}

const dataSource = new DataSource({ context, databaseName: 'app.db' });
await dataSource.initialize();
setGlobalDataSource(dataSource);
```
