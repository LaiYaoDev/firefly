import {
  Controller, Get, Post, Put, Delete,
  PathParam, Body, Query, Inject,
  UseGuards, UseInterceptors, UsePipes,
  UploadedFile, UploadedFiles,
  Public, CurrentUser,
  LoggingInterceptor,
  ValidationPipe,
  NotFoundException,
} from '@firefly/core';
import { JwtGuard } from '@firefly/jwt';
import { UserService, User, UserInput } from '../services/UserService';
import type { JwtPayload } from '@firefly/jwt';
import type { IUploadedFile } from '@firefly/core';

@Controller('users')
@UseGuards(JwtGuard)
@UseInterceptors(LoggingInterceptor)
export class UserController {
  @Inject(UserService)
  private userService: UserService = new UserService();

  @Get()
  @Public()
  findAll(@Query('name') name?: string): User[] {
    const users: User[] = this.userService.findAll();
    if (name) {
      const filtered: User[] = [];
      for (let i = 0; i < users.length; i++) {
        if (users[i].name.toLowerCase().indexOf(name.toLowerCase()) >= 0) {
          filtered.push(users[i]);
        }
      }
      return filtered;
    }
    return users;
  }

  @Get('me')
  getCurrentUser(@CurrentUser() user?: JwtPayload): JwtPayload | undefined {
    return user;
  }

  @Get(':id')
  findOne(@PathParam('id') id: string): User {
    const user: User | undefined = this.userService.findOne(Number(id));
    if (!user) {
      throw new NotFoundException('User #' + id + ' not found');
    }
    return user;
  }

  @Post()
  @UsePipes(ValidationPipe)
  create(@Body() body: UserInput): User {
    return this.userService.create(body);
  }

  @Put(':id')
  @UsePipes(ValidationPipe)
  update(@PathParam('id') id: string, @Body() body: UserInput): User {
    const user: User | undefined = this.userService.update(Number(id), body);
    if (!user) {
      throw new NotFoundException('User #' + id + ' not found');
    }
    return user;
  }

  @Delete(':id')
  remove(@PathParam('id') id: string): ESObject {
    const success: boolean = this.userService.remove(Number(id));
    if (!success) {
      throw new NotFoundException('User #' + id + ' not found');
    }
    return { success: success } as ESObject;
  }

  @Post('upload')
  @Public()
  uploadFile(@UploadedFile('file') file?: IUploadedFile): ESObject {
    if (!file) {
      throw new NotFoundException('No file uploaded');
    }
    return { filename: file.originalname, size: file.size } as ESObject;
  }

  @Post('uploads')
  @Public()
  uploadFiles(@UploadedFiles('files') files?: IUploadedFile[]): ESObject {
    const uploaded: IUploadedFile[] = files || [];
    const names: string[] = [];
    for (let i = 0; i < uploaded.length; i++) {
      names.push(uploaded[i].originalname);
    }
    return { count: uploaded.length, names: names } as ESObject;
  }
}
