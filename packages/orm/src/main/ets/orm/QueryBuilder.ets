import { relationalStore } from '@kit.ArkData';
import { DataSource } from './DataSource';
import { getEntityMetadata } from './Decorators';
import { ColumnMetadata, EntityMetadata, Constructor } from '@firefly/core';

export type WhereCondition = string | Record<string, ESObject>;

interface WherePart {
  sql: string;
  values: relationalStore.ValueType[];
  operator: 'AND' | 'OR';
}

interface SqlAndParams {
  sql: string;
  params: relationalStore.ValueType[];
}

interface SqlAndValues {
  sql: string;
  values: relationalStore.ValueType[];
}

export class QueryBuilder<T> {
  private entityClass: Constructor;
  private dataSource: DataSource;
  private meta: EntityMetadata;
  private whereParts: WherePart[];
  private orderByParts: string[];
  private limitValue?: number;
  private offsetValue?: number;
  private selectFields?: string[];
  private alias?: string;

  constructor(entityClass: Constructor, dataSource: DataSource, alias?: string) {
    this.entityClass = entityClass;
    this.dataSource = dataSource;
    this.alias = alias;
    const meta: EntityMetadata | undefined = getEntityMetadata(entityClass);
    if (!meta) {
      throw new Error('Class is not an entity. Did you forget @Entity()?');
    }
    this.meta = meta;
    this.whereParts = [];
    this.orderByParts = [];
  }

  where(condition: WhereCondition, params?: relationalStore.ValueType[]): QueryBuilder<T> {
    this.whereParts = [];
    return this.addWhere(condition, 'AND', params);
  }

  andWhere(condition: WhereCondition, params?: relationalStore.ValueType[]): QueryBuilder<T> {
    return this.addWhere(condition, 'AND', params);
  }

  orWhere(condition: WhereCondition, params?: relationalStore.ValueType[]): QueryBuilder<T> {
    return this.addWhere(condition, 'OR', params);
  }

  orderBy(field: string, direction: 'ASC' | 'DESC' = 'ASC'): QueryBuilder<T> {
    const col: ColumnMetadata | undefined = this.findColumn(field);
    const columnName: string = col ? col.name : field;
    this.orderByParts.push(this.escapeIdentifier(columnName) + ' ' + direction);
    return this;
  }

  limit(n: number): QueryBuilder<T> {
    this.limitValue = n;
    return this;
  }

  offset(n: number): QueryBuilder<T> {
    this.offsetValue = n;
    return this;
  }

  select(fields: string[]): QueryBuilder<T> {
    const columns: string[] = [];
    for (let i = 0; i < fields.length; i++) {
      const col: ColumnMetadata | undefined = this.findColumn(fields[i]);
      columns.push(col ? this.escapeIdentifier(col.name) : this.escapeIdentifier(fields[i]));
    }
    this.selectFields = columns;
    return this;
  }

  getSql(): SqlAndParams {
    const selectClause: string = this.selectFields ? this.selectFields.join(', ') : '*';
    let sql: string = 'SELECT ' + selectClause + ' FROM ' + this.escapeIdentifier(this.meta.tableName);
    const params: relationalStore.ValueType[] = [];

    if (this.whereParts.length > 0) {
      const whereSql: string = this.buildWhereSql(params);
      sql += ' WHERE ' + whereSql;
    }

    if (this.orderByParts.length > 0) {
      sql += ' ORDER BY ' + this.orderByParts.join(', ');
    }

    if (this.limitValue !== undefined) {
      sql += ' LIMIT ' + this.limitValue;
    }
    if (this.offsetValue !== undefined) {
      sql += ' OFFSET ' + this.offsetValue;
    }

    const result: SqlAndParams = { sql: sql, params: params };
    return result;
  }

  getCountSql(): SqlAndParams {
    let sql: string = 'SELECT COUNT(*) as cnt FROM ' + this.escapeIdentifier(this.meta.tableName);
    const params: relationalStore.ValueType[] = [];

    if (this.whereParts.length > 0) {
      const whereSql: string = this.buildWhereSql(params);
      sql += ' WHERE ' + whereSql;
    }

    const result: SqlAndParams = { sql: sql, params: params };
    return result;
  }

  async getMany(): Promise<T[]> {
    const sqlAndParams: SqlAndParams = this.getSql();
    const sql: string = sqlAndParams.sql;
    const params: relationalStore.ValueType[] = sqlAndParams.params;
    const resultSet: relationalStore.ResultSet = await this.dataSource.querySql(sql, params);
    const list: T[] = [];
    while (resultSet.goToNextRow()) {
      list.push(this.resultSetToEntity(resultSet));
    }
    resultSet.close();
    return list;
  }

  async getOne(): Promise<T | undefined> {
    const originalLimit: number | undefined = this.limitValue;
    this.limitValue = 1;
    const sqlAndParams: SqlAndParams = this.getSql();
    const sql: string = sqlAndParams.sql;
    const params: relationalStore.ValueType[] = sqlAndParams.params;
    this.limitValue = originalLimit;
    const resultSet: relationalStore.ResultSet = await this.dataSource.querySql(sql, params);
    if (!resultSet.goToFirstRow()) {
      resultSet.close();
      return undefined;
    }
    const entity: T = this.resultSetToEntity(resultSet);
    resultSet.close();
    return entity;
  }

  async getCount(): Promise<number> {
    const sqlAndParams: SqlAndParams = this.getCountSql();
    const sql: string = sqlAndParams.sql;
    const params: relationalStore.ValueType[] = sqlAndParams.params;
    const resultSet: relationalStore.ResultSet = await this.dataSource.querySql(sql, params);
    let cnt: number = 0;
    if (resultSet.goToFirstRow()) {
      cnt = resultSet.getLong(resultSet.getColumnIndex('cnt'));
    }
    resultSet.close();
    return cnt;
  }

  private addWhere(condition: WhereCondition, operator: 'AND' | 'OR', params?: relationalStore.ValueType[]): QueryBuilder<T> {
    if (typeof condition === 'string') {
      this.whereParts.push({
        sql: condition,
        values: params || [],
        operator: operator,
      });
      return this;
    }

    const result: WherePart = buildObjectWhere(condition, this.meta, operator);
    if (result.sql.length > 0) {
      this.whereParts.push(result);
    }
    return this;
  }

  private buildWhereSql(params: relationalStore.ValueType[]): string {
    const parts: string[] = [];
    for (let i = 0; i < this.whereParts.length; i++) {
      const part: WherePart = this.whereParts[i];
      if (i === 0) {
        parts.push(part.sql);
      } else {
        parts.push(part.operator + ' ' + part.sql);
      }
      for (let j = 0; j < part.values.length; j++) {
        params.push(part.values[j]);
      }
    }
    return parts.join(' ');
  }

  private findColumn(propertyKey: string): ColumnMetadata | undefined {
    for (let i = 0; i < this.meta.columns.length; i++) {
      if (this.meta.columns[i].propertyKey === propertyKey) {
        return this.meta.columns[i];
      }
    }
    return undefined;
  }

  private escapeIdentifier(name: string): string {
    return '"' + name.replace(/"/g, '""') + '"';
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

function buildObjectWhere(condition: Record<string, ESObject>, meta: EntityMetadata, operator: 'AND' | 'OR'): WherePart {
  const conditions: string[] = [];
  const values: relationalStore.ValueType[] = [];
  const keys: string[] = Object.keys(condition);

  for (let i = 0; i < keys.length; i++) {
    const propertyKey: string = keys[i];
    const col: ColumnMetadata | undefined = findColumn(meta, propertyKey);
    if (!col) {
      continue;
    }
    const columnName: string = '"' + col.name.replace(/"/g, '""') + '"';
    const value: ESObject = (condition as ESObject)[propertyKey];

    if (value === null || value === undefined) {
      conditions.push(columnName + ' IS NULL');
      continue;
    }

    if (typeof value === 'object' && !Array.isArray(value)) {
      const opKeys: string[] = Object.keys(value);
      for (let j = 0; j < opKeys.length; j++) {
        const op: string = opKeys[j];
        const opValue: ESObject = (value as ESObject)[op];
        const opResult: SqlAndValues | undefined = buildOperator(columnName, op, opValue);
        if (opResult) {
          conditions.push(opResult.sql);
          for (let k = 0; k < opResult.values.length; k++) {
            values.push(opResult.values[k]);
          }
        }
      }
    } else {
      conditions.push(columnName + ' = ?');
      values.push(value as relationalStore.ValueType);
    }
  }

  return {
    sql: conditions.join(' AND '),
    values: values,
    operator: operator,
  };
}

function buildOperator(columnName: string, op: string, value: ESObject): SqlAndValues | undefined {
  switch (op) {
    case '$gt':
      return { sql: columnName + ' > ?', values: [value as relationalStore.ValueType] };
    case '$gte':
      return { sql: columnName + ' >= ?', values: [value as relationalStore.ValueType] };
    case '$lt':
      return { sql: columnName + ' < ?', values: [value as relationalStore.ValueType] };
    case '$lte':
      return { sql: columnName + ' <= ?', values: [value as relationalStore.ValueType] };
    case '$ne':
      return { sql: columnName + ' != ?', values: [value as relationalStore.ValueType] };
    case '$like':
      return { sql: columnName + ' LIKE ?', values: [value as relationalStore.ValueType] };
    case '$in':
      if (!Array.isArray(value)) {
        return undefined;
      }
      const placeholders: string[] = [];
      const inValues: relationalStore.ValueType[] = [];
      for (let i = 0; i < value.length; i++) {
        placeholders.push('?');
        inValues.push(value[i] as relationalStore.ValueType);
      }
      return { sql: columnName + ' IN (' + placeholders.join(', ') + ')', values: inValues };
    case '$between':
      if (!Array.isArray(value) || value.length < 2) {
        return undefined;
      }
      return { sql: columnName + ' BETWEEN ? AND ?', values: [value[0] as relationalStore.ValueType, value[1] as relationalStore.ValueType] };
    case '$isNull':
      if (value === true) {
        return { sql: columnName + ' IS NULL', values: [] };
      } else {
        return { sql: columnName + ' IS NOT NULL', values: [] };
      }
    default:
      return undefined;
  }
}

function findColumn(meta: EntityMetadata, propertyKey: string): ColumnMetadata | undefined {
  for (let i = 0; i < meta.columns.length; i++) {
    if (meta.columns[i].propertyKey === propertyKey) {
      return meta.columns[i];
    }
  }
  return undefined;
}
