import { defineMetadata, getMetadata, ColumnMetadata, EntityMetadata, Constructor } from '@firefly/core';

const ENTITY_KEY = 'orm:entity';
const COLUMN_KEY = 'orm:column';
const PK_KEY = 'orm:pk';
const AUTOINC_KEY = 'orm:autoinc';

interface EntityMetaRecord {
  tableName: string;
}

export function Entity(tableName?: string): ClassDecorator {
  return (target) => {
    const record: EntityMetaRecord = { tableName: tableName || (target as ESObject).constructor.name };
    defineMetadata(ENTITY_KEY, record, target);
  };
}

export function Column(options: Partial<ColumnMetadata> = {}): PropertyDecorator {
  return (target, propertyKey) => {
    const meta: ColumnMetadata = {
      propertyKey: propertyKey as string,
      name: options.name || (propertyKey as string),
      type: options.type || 'TEXT',
      nullable: options.nullable ?? true,
      defaultValue: options.defaultValue,
    };
    const existing: ColumnMetadata[] = getMetadata(COLUMN_KEY, target.constructor) as ColumnMetadata[] || [];
    existing.push(meta);
    defineMetadata(COLUMN_KEY, existing, target.constructor);
  };
}

export function PrimaryKey(): PropertyDecorator {
  return (target, propertyKey) => {
    defineMetadata(PK_KEY, propertyKey as string, target.constructor);
  };
}

export function AutoIncrement(): PropertyDecorator {
  return (target, propertyKey) => {
    defineMetadata(AUTOINC_KEY, true, target.constructor);
  };
}

export function getEntityMetadata(target: Constructor): EntityMetadata | undefined {
  const entityMeta: ESObject = getMetadata(ENTITY_KEY, target);
  if (!entityMeta) return undefined;

  const columns: ColumnMetadata[] = getMetadata(COLUMN_KEY, target) as ColumnMetadata[] || [];
  const pk: string = getMetadata(PK_KEY, target) as string || 'id';
  const autoInc: boolean = !!getMetadata(AUTOINC_KEY, target);

  const hasPk: boolean = columns.some((c: ColumnMetadata) => c.name === pk);
  if (!hasPk) {
    const pkColumn: ColumnMetadata = {
      propertyKey: pk,
      name: pk,
      type: 'INTEGER',
      nullable: false,
    };
    columns.unshift(pkColumn);
  }

  return {
    tableName: (entityMeta as EntityMetaRecord).tableName,
    columns: columns,
    primaryKey: pk,
    autoIncrement: autoInc,
  };
}
