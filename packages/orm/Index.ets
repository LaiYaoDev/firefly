// ========== @firefly/orm — ORM 模块 ==========
export { Entity, Column, PrimaryKey, AutoIncrement, getEntityMetadata } from './src/main/ets/orm/Decorators';
export { DataSource } from './src/main/ets/orm/DataSource';
export { BaseRepository } from './src/main/ets/orm/BaseRepository';
export { QueryBuilder } from './src/main/ets/orm/QueryBuilder';
export type { WhereCondition } from './src/main/ets/orm/QueryBuilder';
export { setGlobalDataSource, getGlobalDataSource } from './src/main/ets/orm/GlobalDataSource';
