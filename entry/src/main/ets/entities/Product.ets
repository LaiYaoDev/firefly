import { Entity, Column, PrimaryKey, AutoIncrement } from '@firefly/orm';

@Entity('products')
export class Product {
  @PrimaryKey()
  @AutoIncrement()
  @Column({ type: 'INTEGER', nullable: false })
  id: number = 0;

  @Column({ type: 'TEXT', nullable: false })
  name: string = '';

  @Column({ type: 'REAL', nullable: true })
  price: number = 0;

  @Column({ type: 'TEXT', nullable: true })
  description: string = '';

  @Column({ type: 'INTEGER', nullable: true, defaultValue: 0 })
  stock: number = 0;
}
