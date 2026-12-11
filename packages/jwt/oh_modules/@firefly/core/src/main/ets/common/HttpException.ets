export class HttpException extends Error {
  statusCode: number;
  message: string;
  data: Object | undefined;

  constructor(statusCode: number, message: string, data?: Object) {
    super(message);
    this.name = 'HttpException';
    this.statusCode = statusCode;
    this.message = message;
    this.data = data;
  }
}

export class BadRequestException extends HttpException {
  constructor(message: string = 'Bad Request') {
    super(400, message);
  }
}

export class UnauthorizedException extends HttpException {
  constructor(message: string = 'Unauthorized') {
    super(401, message);
  }
}

export class NotFoundException extends HttpException {
  constructor(message: string = 'Not Found') {
    super(404, message);
  }
}

export class ForbiddenException extends HttpException {
  constructor(message: string = 'Forbidden') {
    super(403, message);
  }
}

export class InternalServerErrorException extends HttpException {
  constructor(message: string = 'Internal Server Error') {
    super(500, message);
  }
}

export class PayloadTooLargeException extends HttpException {
  constructor(message: string = 'Payload Too Large') {
    super(413, message);
  }
}

export class RequestHeaderFieldsTooLargeException extends HttpException {
  constructor(message: string = 'Request Header Fields Too Large') {
    super(431, message);
  }
}
