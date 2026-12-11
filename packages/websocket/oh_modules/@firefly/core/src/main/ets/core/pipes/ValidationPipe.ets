import { Injectable } from '../Decorators';
import { PipeTransform, ArgumentMetadata } from '../Types';
import { BadRequestException } from '../../common/HttpException';

@Injectable()
export class ValidationPipe implements PipeTransform {
  transform(value: Object, metadata: ArgumentMetadata): Object {
    if (metadata.type === 'body') {
      if (value === undefined || value === null) {
        throw new BadRequestException('Body is required');
      }
      if (typeof value !== 'object') {
        throw new BadRequestException('Invalid body format');
      }
    }
    return value;
  }
}
