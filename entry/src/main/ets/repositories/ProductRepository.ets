import { Injectable, Inject } from '@firefly/core';
import { BaseRepository, DataSource } from '@firefly/orm';
import { Product } from '../entities/Product';

@Injectable()
export class ProductRepository extends BaseRepository<Product> {
  constructor(@Inject(DataSource) dataSource: DataSource) {
    super(Product, dataSource);
  }

  async init(): Promise<void> {
    await this.createTable();
  }
}
