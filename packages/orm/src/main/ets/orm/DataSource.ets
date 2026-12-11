import { relationalStore } from '@kit.ArkData';
import { Logger } from '@firefly/core';

export interface DataSourceOptions {
  context: Context;
  databaseName: string;
  securityLevel?: relationalStore.SecurityLevel;
}

export class DataSource {
  private options: DataSourceOptions;
  private rdbStore: relationalStore.RdbStore | undefined;
  private inTransaction: boolean;

  constructor(options: DataSourceOptions) {
    this.options = options;
    this.inTransaction = false;
  }

  async initialize(): Promise<void> {
    const config: relationalStore.StoreConfig = {
      name: this.options.databaseName,
      securityLevel: this.options.securityLevel ?? relationalStore.SecurityLevel.S1,
    };
    this.rdbStore = await relationalStore.getRdbStore(this.options.context, config);
    Logger.info('RDB store initialized: %{public}s', this.options.databaseName);
  }

  async executeSql(sql: string, bindArgs?: Array<relationalStore.ValueType>): Promise<void> {
    if (!this.rdbStore) {
      throw new Error('DataSource not initialized');
    }
    await this.rdbStore.executeSql(sql, bindArgs);
  }

  async querySql(sql: string, bindArgs?: Array<relationalStore.ValueType>): Promise<relationalStore.ResultSet> {
    if (!this.rdbStore) {
      throw new Error('DataSource not initialized');
    }
    return this.rdbStore.querySql(sql, bindArgs);
  }

  getStore(): relationalStore.RdbStore {
    if (!this.rdbStore) {
      throw new Error('DataSource not initialized');
    }
    return this.rdbStore;
  }

  isInTransaction(): boolean {
    return this.inTransaction;
  }

  async beginTransaction(): Promise<void> {
    if (this.inTransaction) {
      throw new Error('Transaction already started');
    }
    await this.executeSql('BEGIN');
    this.inTransaction = true;
  }

  async commit(): Promise<void> {
    if (!this.inTransaction) {
      throw new Error('No active transaction');
    }
    await this.executeSql('COMMIT');
    this.inTransaction = false;
  }

  async rollback(): Promise<void> {
    if (!this.inTransaction) {
      throw new Error('No active transaction');
    }
    await this.executeSql('ROLLBACK');
    this.inTransaction = false;
  }

  async transaction<R>(callback: (dataSource: DataSource) => Promise<R>): Promise<R> {
    await this.beginTransaction();
    try {
      const result: R = await callback(this);
      await this.commit();
      return result;
    } catch (err) {
      try {
        await this.rollback();
      } catch (rollbackErr) {
        Logger.error('Transaction rollback failed', rollbackErr);
      }
      if (err instanceof Error) {
        throw new Error(err.message);
      }
      throw new Error('Transaction failed');
    }
  }
}
