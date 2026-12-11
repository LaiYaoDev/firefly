import { describe, it, expect } from '@ohos/hypium';
import { QueryBuilder, WhereCondition } from '../main/ets/orm/QueryBuilder';
import { DataSource } from '../main/ets/orm/DataSource';
import { Entity, Column, PrimaryKey } from '../main/ets/orm/Decorators';

@Entity('users')
class TestUser {
  @PrimaryKey()
  @Column({ type: 'INTEGER' })
  id!: number;

  @Column({ type: 'TEXT' })
  name!: string;

  @Column({ type: 'INTEGER' })
  age!: number;
}

function mockDataSource(): DataSource {
  return {} as DataSource;
}

export default function queryBuilderTest() {
  describe('QueryBuilder', () => {
    it('should generate basic select SQL', 0, () => {
      const qb: QueryBuilder<TestUser> = new QueryBuilder<TestUser>(TestUser, mockDataSource());
      const result = qb.getSql();
      expect(result.sql).assertEqual('SELECT * FROM "users"');
      expect(result.params.length).assertEqual(0);
    });

    it('should generate equal condition SQL', 0, () => {
      const qb: QueryBuilder<TestUser> = new QueryBuilder<TestUser>(TestUser, mockDataSource());
      const result = qb.where({ name: 'Alice' }).getSql();
      expect(result.sql.indexOf('WHERE "name" = ?')).assertLarger(0);
      expect(result.params[0]).assertEqual('Alice');
    });

    it('should generate comparison operator SQL', 0, () => {
      const qb: QueryBuilder<TestUser> = new QueryBuilder<TestUser>(TestUser, mockDataSource());
      const result = qb.where({ age: { $gt: 18 } }).getSql();
      expect(result.sql.indexOf('WHERE "age" > ?')).assertLarger(0);
      expect(result.params[0]).assertEqual(18);
    });

    it('should generate AND and OR conditions', 0, () => {
      const qb: QueryBuilder<TestUser> = new QueryBuilder<TestUser>(TestUser, mockDataSource());
      const result = qb.where({ age: { $gte: 18 } }).andWhere({ name: 'Alice' }).orWhere({ age: { $lt: 10 } }).getSql();
      expect(result.sql.indexOf('"age" >= ?')).assertLarger(0);
      expect(result.sql.indexOf('AND "name" = ?')).assertLarger(0);
      expect(result.sql.indexOf('OR "age" < ?')).assertLarger(0);
    });

    it('should generate ORDER BY LIMIT OFFSET', 0, () => {
      const qb: QueryBuilder<TestUser> = new QueryBuilder<TestUser>(TestUser, mockDataSource());
      const result = qb.orderBy('age', 'DESC').limit(10).offset(20).getSql();
      expect(result.sql.indexOf('ORDER BY "age" DESC')).assertLarger(0);
      expect(result.sql.indexOf('LIMIT 10')).assertLarger(0);
      expect(result.sql.indexOf('OFFSET 20')).assertLarger(0);
    });

    it('should generate COUNT SQL', 0, () => {
      const qb: QueryBuilder<TestUser> = new QueryBuilder<TestUser>(TestUser, mockDataSource());
      const result = qb.where({ name: 'Alice' }).getCountSql();
      expect(result.sql.indexOf('SELECT COUNT(*) as cnt FROM "users"')).assertLarger(0);
      expect(result.sql.indexOf('WHERE "name" = ?')).assertLarger(0);
    });

    it('should generate IN operator SQL', 0, () => {
      const qb: QueryBuilder<TestUser> = new QueryBuilder<TestUser>(TestUser, mockDataSource());
      const result = qb.where({ id: { $in: [1, 2, 3] } }).getSql();
      expect(result.sql.indexOf('"id" IN (?, ?, ?)')).assertLarger(0);
      expect(result.params.length).assertEqual(3);
    });

    it('should generate LIKE operator SQL', 0, () => {
      const qb: QueryBuilder<TestUser> = new QueryBuilder<TestUser>(TestUser, mockDataSource());
      const result = qb.where({ name: { $like: '%Alice%' } }).getSql();
      expect(result.sql.indexOf('"name" LIKE ?')).assertLarger(0);
      expect(result.params[0]).assertEqual('%Alice%');
    });
  });
}
