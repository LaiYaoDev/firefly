import { DataSource } from './DataSource';

export let globalDataSource: DataSource | undefined = undefined;

export function setGlobalDataSource(ds: DataSource): void {
  globalDataSource = ds;
}

export function getGlobalDataSource(): DataSource {
  if (!globalDataSource) {
    throw new Error('Global DataSource not initialized. Call setGlobalDataSource() first.');
  }
  return globalDataSource;
}
