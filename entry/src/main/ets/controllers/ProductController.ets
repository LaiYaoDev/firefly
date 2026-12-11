import {
  Controller, Get, Post, Put, Delete,
  PathParam, Body, Query, Inject,
  UseGuards, UsePipes,
  Public,
  ValidationPipe,
  NotFoundException,
} from '@firefly/core';
import { ApiTags, ApiOperation, ApiResponse, ApiParam, ApiBody } from '@firefly/swagger';
import { JwtGuard } from '@firefly/jwt';
import { ProductRepository } from '../repositories/ProductRepository';
import { Product } from '../entities/Product';

interface ProductFilter {
  name: string;
}

@Controller('products')
@UseGuards(JwtGuard)
@ApiTags('Products', '商品管理')
export class ProductController {
  @Inject(ProductRepository)
  private productRepo!: ProductRepository;

  @Get()
  @Public()
  @ApiOperation({ summary: '查询所有商品', description: '支持按名称过滤' })
  @ApiResponse({ status: 200, description: '商品列表' })
  async findAll(@Query('name') name?: string): Promise<Product[]> {
    if (name) {
      const filter: ProductFilter = { name: name };
      return this.productRepo.find(filter);
    }
    return this.productRepo.findAll();
  }

  @Get(':id')
  @ApiOperation({ summary: '查询单个商品' })
  @ApiParam('id', '商品ID', true)
  @ApiResponse({ status: 200, description: '商品详情' })
  @ApiResponse({ status: 404, description: '商品不存在' })
  async findOne(@PathParam('id') id: string): Promise<Product> {
    const product: Product | undefined = await this.productRepo.findById(Number(id));
    if (!product) {
      throw new NotFoundException('Product #' + id + ' not found');
    }
    return product;
  }

  @Post()
  @UsePipes(ValidationPipe)
  @ApiOperation({ summary: '创建商品' })
  @ApiBody('商品信息')
  @ApiResponse({ status: 201, description: '创建成功' })
  async create(@Body() body: Product): Promise<ESObject> {
    const id: number = await this.productRepo.save(body);
    return { id: id } as ESObject;
  }

  @Put(':id')
  @UsePipes(ValidationPipe)
  @ApiOperation({ summary: '更新商品' })
  @ApiParam('id', '商品ID', true)
  async update(@PathParam('id') id: string, @Body() body: Product): Promise<Product> {
    await this.productRepo.update(Number(id), body);
    const product: Product | undefined = await this.productRepo.findById(Number(id));
    if (!product) {
      throw new NotFoundException('Product #' + id + ' not found');
    }
    return product;
  }

  @Delete(':id')
  @ApiOperation({ summary: '删除商品' })
  @ApiParam('id', '商品ID', true)
  @ApiResponse({ status: 200, description: '删除成功' })
  async remove(@PathParam('id') id: string): Promise<ESObject> {
    await this.productRepo.delete(Number(id));
    return { success: true } as ESObject;
  }
}
