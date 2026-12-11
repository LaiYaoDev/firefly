import { relationalStore } from '@kit.ArkData';
import { DataSource } from './DataSource';
import { getEntityMetadata } from './Decorators';
import { ColumnMetadata, EntityMetadata, Constructor, Logger } from '@firefly/core';
import { QueryBuilder, WhereCondition } from './QueryBuilder';

interface EntryItem {
  key: string;
  value: ESObject;
}

interface ConditionResult {
  hasCondition: boolean;
  sql: string;
  values: relationalStore.ValueType[];
}

export interface PaginateResult<T> {
  list: T[];
  total: number;
  page: number;
  pageSize: number;
}

export interface FindAndCountResult<T> {
  list: T[];
  total: number;
}

export class BaseRepository<T> {
  private entityClass: Constructor;
  private dataSource: DataSource;
  private meta: EntityMetadata;

  constructor(entityClass: Constructor, dataSource: DataSource) {
    this.entityClass = entityClass;
    this.dataSource = dataSource;
    const meta: EntityMetadata | undefined = getEntityMetadata(entityClass);
    if (!meta) {
      throw new Error('Class is not an entity. Did you forget @Entity()?');
    }
    this.meta = meta;
  }

  async createTable(): Promise<void> {
    const columnsSql: string[] = [];
    for (let i = 0; i < this.meta.columns.length; i++) {
      const col: ColumnMetadata = this.meta.columns[i];
      let sql: string = col.name + ' ' + col.type;
      if (col.name === this.meta.primaryKey) {
        sql += ' PRIMARY KEY';
        if (this.meta.autoIncrement) {
          sql += ' AUTOINCREMENT';
        }
      }
      if (col.nullable === false) {
        sql += ' NOT NULL';
      }
      if (col.defaultValue !== undefined) {
        sql += ' DEFAULT ' + JSON.stringify(col.defaultValue);
      }
      columnsSql.push(sql);
    }

    const sql: string = 'CREATE TABLE IF NOT EXISTS ' + this.meta.tableName + ' (' + columnsSql.join(', ') + ')';
    await this.dataSource.executeSql(sql);
    Logger.info('Table created: %{public}s', this.meta.tableName);
  }

  async save(entity: ESObject): Promise<number> {
    const entries: EntryItem[] = [];
    const entityObj: ESObject = entity;
    for (let i = 0; i < this.meta.columns.length; i++) {
      const col: ColumnMetadata = this.meta.columns[i];
      if ((entityObj as ESObject)[col.propertyKey] !== undefined) {
        entries.push({ key: col.name, value: (entityObj as ESObject)[col.propertyKey] });
      }
    }

    const columns: string[] = [];
    const placeholders: string[] = [];
    const values: relationalStore.ValueType[] = [];
    for (let i = 0; i < entries.length; i++) {
      columns.push(entries[i].key);
      placeholders.push('?');
      values.push(entries[i].value as relationalStore.ValueType);
    }

    const sql: string = 'INSERT INTO ' + this.meta.tableName + ' (' + columns.join(', ') + ') VALUES (' + placeholders.join(', ') + ')';
    await this.dataSource.executeSql(sql, values);

    const resultSet: relationalStore.ResultSet = await this.dataSource.querySql('SELECT last_insert_rowid() as id');
    let id: number = -1;
    if (resultSet.goToFirstRow()) {
      id = resultSet.getLong(resultSet.getColumnIndex('id'));
    }
    resultSet.close();
    return id;
  }

  async findById(id: number | string): Promise<T | undefined> {
    const sql: string = 'SELECT * FROM ' + this.meta.tableName + ' WHERE ' + this.meta.primaryKey + ' = ?';
    const resultSet: relationalStore.ResultSet = await this.dataSource.querySql(sql, [id as relationalStore.ValueType]);
    if (!resultSet.goToFirstRow()) {
      resultSet.close();
      return undefined;
    }
    const entity: T = this.resultSetToEntity(resultSet);
    resultSet.close();
    return entity;
  }

  async findAll(): Promise<T[]> {
    const sql: string = 'SELECT * FROM ' + this.meta.tableName;
    const resultSet: relationalStore.ResultSet = await this.dataSource.querySql(sql);
    const list: T[] = [];
    while (resultSet.goToNextRow()) {
      list.push(this.resultSetToEntity(resultSet));
    }
    resultSet.close();
    return list;
  }

  async findOne(where: ESObject): Promise<T | undefined> {
    const condition: ConditionResult = buildWhere(where, this.meta);
    if (!condition.hasCondition) {
      return undefined;
    }
    const sql: string = 'SELECT * FROM ' + this.meta.tableName + ' WHERE ' + condition.sql + ' LIMIT 1';
    const resultSet: relationalStore.ResultSet = await this.dataSource.querySql(sql, condition.values);
    if (!resultSet.goToFirstRow()) {
      resultSet.close();
      return undefined;
    }
    const entity: T = this.resultSetToEntity(resultSet);
    resultSet.close();
    return entity;
  }

  async find(where: ESObject): Promise<T[]> {
    const condition: ConditionResult = buildWhere(where, this.meta);
    const sql: string = condition.hasCondition
      ? 'SELECT * FROM ' + this.meta.tableName + ' WHERE ' + condition.sql
      : 'SELECT * FROM ' + this.meta.tableName;
    const resultSet: relationalStore.ResultSet = await this.dataSource.querySql(sql, condition.values);
    const list: T[] = [];
    while (resultSet.goToNextRow()) {
      list.push(this.resultSetToEntity(resultSet));
    }
    resultSet.close();
    return list;
  }

  async update(id: number | string, entity: ESObject): Promise<void> {
    const entries: EntryItem[] = [];
    const entityObj: ESObject = entity;
    for (let i = 0; i < this.meta.columns.length; i++) {
      const col: ColumnMetadata = this.meta.columns[i];
      if (col.name !== this.meta.primaryKey && (entityObj as ESObject)[col.propertyKey] !== undefined) {
        entries.push({ key: col.name, value: (entityObj as ESObject)[col.propertyKey] });
      }
    }

    const sets: string[] = [];
    const values: relationalStore.ValueType[] = [];
    for (let i = 0; i < entries.length; i++) {
      sets.push(entries[i].key + ' = ?');
      values.push(entries[i].value as relationalStore.ValueType);
    }
    values.push(id as relationalStore.ValueType);

    const sql: string = 'UPDATE ' + this.meta.tableName + ' SET ' + sets.join(', ') + ' WHERE ' + this.meta.primaryKey + ' = ?';
    await this.dataSource.executeSql(sql, values);
  }

  async delete(id: number | string): Promise<void> {
    const sql: string = 'DELETE FROM ' + this.meta.tableName + ' WHERE ' + this.meta.primaryKey + ' = ?';
    await this.dataSource.executeSql(sql, [id as relationalStore.ValueType]);
  }

  async deleteWhere(where: ESObject): Promise<void> {
    const condition: ConditionResult = buildWhere(where, this.meta);
    if (!condition.hasCondition) {
      return;
    }
    const sql: string = 'DELETE FROM ' + this.meta.tableName + ' WHERE ' + condition.sql;
    await this.dataSource.executeSql(sql, condition.values);
  }

  async insertMany(entities: ESObject[]): Promise<number[]> {
    if (entities.length === 0) {
      return [];
    }
    const ids: number[] = [];
    const inTx: boolean = this.dataSource.isInTransaction();
    if (!inTx) {
      await this.dataSource.beginTransaction();
    }
    try {
      for (let i = 0; i < entities.length; i++) {
        const id: number = await this.save(entities[i]);
        ids.push(id);
      }
      if (!inTx) {
        await this.dataSource.commit();
      }
    } catch (err) {
      if (!inTx) {
        try {
          await this.dataSource.rollback();
        } catch (rollbackErr) {
          Logger.error('insertMany rollback failed', rollbackErr);
        }
      }
      if (err instanceof Error) {
        throw new Error(err.message);
      }
      throw new Error('insertMany failed');
    }
    return ids;
  }

  async updateMany(where: ESObject, entity: ESObject): Promise<number> {
    const condition: ConditionResult = buildWhere(where, this.meta);
    if (!condition.hasCondition) {
      return 0;
    }

    const entries: EntryItem[] = [];
    const entityObj: ESObject = entity;
    for (let i = 0; i < this.meta.columns.length; i++) {
      const col: ColumnMetadata = this.meta.columns[i];
      if (col.name !== this.meta.primaryKey && (entityObj as ESObject)[col.propertyKey] !== undefined) {
        entries.push({ key: col.name, value: (entityObj as ESObject)[col.propertyKey] });
      }
    }
    if (entries.length === 0) {
      return 0;
    }

    const sets: string[] = [];
    const values: relationalStore.ValueType[] = [];
    for (let i = 0; i < entries.length; i++) {
      sets.push(entries[i].key + ' = ?');
      values.push(entries[i].value as relationalStore.ValueType);
    }

    const sql: string = 'UPDATE ' + this.meta.tableName + ' SET ' + sets.join(', ') + ' WHERE ' + condition.sql;
    values.push(...condition.values);

    const inTx: boolean = this.dataSource.isInTransaction();
    if (!inTx) {
      await this.dataSource.beginTransaction();
    }
    try {
      await this.dataSource.executeSql(sql, values);
      if (!inTx) {
        await this.dataSource.commit();
      }
      return 1;
    } catch (err) {
      if (!inTx) {
        try {
          await this.dataSource.rollback();
        } catch (rollbackErr) {
          Logger.error('updateMany rollback failed', rollbackErr);
        }
      }
      if (err instanceof Error) {
        throw new Error(err.message);
      }
      throw new Error('updateMany failed');
    }
  }

  async upsert(entity: ESObject, conflictColumns: string[]): Promise<number> {
    const entries: EntryItem[] = [];
    const entityObj: ESObject = entity;
    for (let i = 0; i < this.meta.columns.length; i++) {
      const col: ColumnMetadata = this.meta.columns[i];
      if ((entityObj as ESObject)[col.propertyKey] !== undefined) {
        entries.push({ key: col.name, value: (entityObj as ESObject)[col.propertyKey] });
      }
    }
    if (entries.length === 0) {
      throw new Error('Upsert entity has no values');
    }

    const columns: string[] = [];
    const placeholders: string[] = [];
    const values: relationalStore.ValueType[] = [];
    for (let i = 0; i < entries.length; i++) {
      columns.push(entries[i].key);
      placeholders.push('?');
      values.push(entries[i].value as relationalStore.ValueType);
    }

    const updates: string[] = [];
    for (let i = 0; i < entries.length; i++) {
      updates.push(entries[i].key + ' = excluded.' + entries[i].key);
    }

    const conflict: string = conflictColumns.length > 0
      ? conflictColumns.map((c: string) => '"' + c.replace(/"/g, '""') + '"').join(', ')
      : '"' + this.meta.primaryKey.replace(/"/g, '""') + '"';

    const sql: string = 'INSERT INTO ' + this.meta.tableName + ' (' + columns.join(', ') + ') VALUES (' +
      placeholders.join(', ') + ') ON CONFLICT(' + conflict + ') DO UPDATE SET ' + updates.join(', ');

    await this.dataSource.executeSql(sql, values);

    const resultSet: relationalStore.ResultSet = await this.dataSource.querySql('SELECT last_insert_rowid() as id');
    let id: number = -1;
    if (resultSet.goToFirstRow()) {
      id = resultSet.getLong(resultSet.getColumnIndex('id'));
    }
    resultSet.close();
    return id;
  }

  async count(): Promise<number> {
    const sql: string = 'SELECT COUNT(*) as cnt FROM ' + this.meta.tableName;
    const resultSet: relationalStore.ResultSet = await this.dataSource.querySql(sql);
    let cnt: number = 0;
    if (resultSet.goToFirstRow()) {
      cnt = resultSet.getLong(resultSet.getColumnIndex('cnt'));
    }
    resultSet.close();
    return cnt;
  }

  createQueryBuilder(alias?: string): QueryBuilder<T> {
    return new QueryBuilder<T>(this.entityClass, this.dataSource, alias);
  }

  async paginate(page: number, pageSize: number, where?: WhereCondition): Promise<PaginateResult<T>> {
    const qb: QueryBuilder<T> = this.createQueryBuilder();
    if (where !== undefined) {
      qb.where(where);
    }
    const total: number = await qb.getCount();
    const list: T[] = await qb.limit(pageSize).offset((page - 1) * pageSize).getMany();
    const result: PaginateResult<T> = { list: list, total: total, page: page, pageSize: pageSize };
    return result;
  }

  async findAndCount(where?: WhereCondition): Promise<FindAndCountResult<T>> {
    const qb: QueryBuilder<T> = this.createQueryBuilder();
    if (where !== undefined) {
      qb.where(where);
    }
    const total: number = await qb.getCount();
    const list: T[] = await qb.getMany();
    const result: FindAndCountResult<T> = { list: list, total: total };
    return result;
  }

  private resultSetToEntity(resultSet: relationalStore.ResultSet): T {
    const obj: ESObject = {};
    for (let i = 0; i < this.meta.columns.length; i++) {
      const col: ColumnMetadata = this.meta.columns[i];
      const idx: number = resultSet.getColumnIndex(col.name);
      if (idx >= 0) {
        if (col.type === 'INTEGER') {
          (obj as ESObject)[col.propertyKey] = resultSet.getLong(idx);
        } else if (col.type === 'REAL') {
          (obj as ESObject)[col.propertyKey] = resultSet.getDouble(idx);
        } else if (col.type === 'BLOB') {
          (obj as ESObject)[col.propertyKey] = resultSet.getBlob(idx);
        } else {
          (obj as ESObject)[col.propertyKey] = resultSet.getString(idx);
        }
      }
    }
    return obj as T;
  }
}

function buildWhere(where: ESObject, meta: EntityMetadata): ConditionResult {
  const conditions: string[] = [];
  const values: relationalStore.ValueType[] = [];
  const keys: string[] = Object.keys(where);
  for (let i = 0; i < keys.length; i++) {
    const propertyKey: string = keys[i];
    const col: ColumnMetadata | undefined = findColumn(meta, propertyKey);
    if (col) {
      conditions.push(col.name + ' = ?');
      values.push((where as ESObject)[propertyKey] as relationalStore.ValueType);
    }
  }
  return {
    hasCondition: conditions.length > 0,
    sql: conditions.join(' AND '),
    values: values,
  };
}

function findColumn(meta: EntityMetadata, propertyKey: string): ColumnMetadata | undefined {
  for (let i = 0; i < meta.columns.length; i++) {
    if (meta.columns[i].propertyKey === propertyKey) {
      return meta.columns[i];
    }
  }
  return undefined;
}
