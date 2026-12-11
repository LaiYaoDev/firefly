import hilog from '@ohos.hilog';
import { BusinessError } from '@ohos.base';

type IMessage = string | boolean | number | object | bigint;
type IMessages = Array<IMessage>;

export interface LoggerContext {
  requestId?: string;
}

interface LogRecord {
  level: string;
  tag: string;
  message: string;
  timestamp?: string;
  requestId?: string;
}

export interface LoggerOptions {
  format?: 'text' | 'json';
  includeTimestamp?: boolean;
}

export class Logger {

  private static logSize: number = 2048;
  private static domain: number = 0x0000;
  private static tag: string = 'WebServerApp';
  private static showLog: boolean = true;
  private static isHilog: boolean = true;
  private static format: 'text' | 'json' = 'text';
  private static includeTimestamp: boolean = false;

  static init(
    domain: number = Logger.domain,
    tag: string = Logger.tag,
    showLog: boolean = true,
    isHilog: boolean = true,
    options?: LoggerOptions
  ): void {
    Logger.domain = domain;
    Logger.tag = tag;
    Logger.showLog = showLog;
    Logger.isHilog = isHilog;
    if (options) {
      Logger.configure(options);
    }
  }

  static configure(options: LoggerOptions): void {
    if (options.format !== undefined) {
      Logger.format = options.format;
    }
    if (options.includeTimestamp !== undefined) {
      Logger.includeTimestamp = options.includeTimestamp;
    }
  }

  static setDomain(domain: number = Logger.domain): void {
    Logger.domain = domain;
  }

  static setTag(tag: string = Logger.tag): void {
    Logger.tag = tag;
  }

  static setShowLog(showLog: boolean = true): void {
    Logger.showLog = showLog;
  }

  public static setHilog(isHilog: boolean): void {
    Logger.isHilog = isHilog;
  }

  static debug(...args: (LoggerContext | IMessage)[]): void {
    Logger.uniLog(args as IMessages, hilog.LogLevel.DEBUG);
  }

  static info(...args: (LoggerContext | IMessage)[]): void {
    Logger.uniLog(args as IMessages, hilog.LogLevel.INFO);
  }

  static warn(...args: (LoggerContext | IMessage)[]): void {
    Logger.uniLog(args as IMessages, hilog.LogLevel.WARN);
  }

  static error(...args: (LoggerContext | IMessage)[]): void {
    Logger.uniLog(args as IMessages, hilog.LogLevel.ERROR);
  }

  static fatal(...args: (LoggerContext | IMessage)[]): void {
    Logger.uniLog(args as IMessages, hilog.LogLevel.FATAL);
  }

  static print(msg: object | string): void {
    try {
      let content: string = '';
      if (typeof msg === 'object') {
        if (msg instanceof Error) {
          content = content + Logger.getErrorStr(msg, false);
        } else {
          content = content + Logger.getObjectToJson(msg, false);
        }
      } else if (typeof msg === 'string') {
        if ((msg.startsWith('{') && msg.endsWith('}')) || (msg.startsWith('[') && msg.endsWith(']'))) {
          let obj: ESObject = JSON.parse(msg.toString()) ?? new Object(msg);
          content = content + Logger.getObjectToJson(obj, false);
        } else {
          content = content + msg;
        }
      }
      const chunks: string[] = Logger.chunkString(content, Logger.logSize);
      for (let i = 0; i < chunks.length; i++) {
        Logger.levelLog('\n' + chunks[i], hilog.LogLevel.DEBUG);
      }
    } catch (err) {
      Logger.error('Logger.print failed', err);
    }
  }

  private static uniLog(messages: IMessages, level: hilog.LogLevel): void {
    if (!Logger.showLog) {
      return;
    }
    const ctx: LoggerContext | undefined = Logger.extractContext(messages);
    const rawMessages: IMessage[] = ctx ? messages.slice(1) as IMessage[] : messages;
    const content: string = Logger.getMessage(rawMessages);
    const chunks: string[] = Logger.chunkString(content, Logger.logSize);
    for (let i = 0; i < chunks.length; i++) {
      const msg: string = Logger.formatMessage(chunks[i], level, ctx);
      Logger.levelLog(msg, level);
    }
  }

  private static extractContext(messages: IMessages): LoggerContext | undefined {
    if (messages.length === 0) {
      return undefined;
    }
    const first: IMessage = messages[0];
    if (typeof first === 'object' && first !== null && !Array.isArray(first) && !(first instanceof Error)) {
      const ctx: ESObject = first as ESObject;
      if (typeof ctx.requestId === 'string') {
        return {
          requestId: ctx.requestId,
        } as LoggerContext;
      }
    }
    return undefined;
  }

  private static formatMessage(content: string, level: hilog.LogLevel, ctx?: LoggerContext): string {
    if (Logger.format === 'json') {
      const record: LogRecord = {
        level: Logger.levelName(level),
        tag: Logger.tag,
        message: content,
      };
      if (Logger.includeTimestamp) {
        record.timestamp = new Date().toISOString();
      }
      if (ctx && ctx.requestId !== undefined) {
        record.requestId = ctx.requestId;
      }
      return JSON.stringify(record);
    }

    let prefix: string = '';
    if (Logger.includeTimestamp) {
      prefix = '[' + new Date().toISOString() + '] ';
    }
    if (ctx && ctx.requestId) {
      prefix = prefix + '[' + ctx.requestId + '] ';
    }
    return prefix + content;
  }

  private static levelName(level: hilog.LogLevel): string {
    switch (level) {
      case hilog.LogLevel.DEBUG:
        return 'DEBUG';
      case hilog.LogLevel.INFO:
        return 'INFO';
      case hilog.LogLevel.WARN:
        return 'WARN';
      case hilog.LogLevel.ERROR:
        return 'ERROR';
      case hilog.LogLevel.FATAL:
        return 'FATAL';
      default:
        return 'UNKNOWN';
    }
  }

  private static levelLog(msg: string, level: hilog.LogLevel): void {
    if (Logger.isHilog) {
      switch (level) {
        case hilog.LogLevel.DEBUG:
          hilog.debug(Logger.domain, Logger.tag, msg);
          break;
        case hilog.LogLevel.INFO:
          hilog.info(Logger.domain, Logger.tag, msg);
          break;
        case hilog.LogLevel.WARN:
          hilog.warn(Logger.domain, Logger.tag, msg);
          break;
        case hilog.LogLevel.ERROR:
          hilog.error(Logger.domain, Logger.tag, msg);
          break;
        case hilog.LogLevel.FATAL:
          hilog.fatal(Logger.domain, Logger.tag, msg);
          break;
      }
    } else {
      switch (level) {
        case hilog.LogLevel.DEBUG:
          console.debug(msg);
          break;
        case hilog.LogLevel.INFO:
          console.info(msg);
          break;
        case hilog.LogLevel.WARN:
          console.warn(msg);
          break;
        case hilog.LogLevel.ERROR:
          console.error(msg);
          break;
        case hilog.LogLevel.FATAL:
          console.log(msg);
          break;
      }
    }
  }

  private static getMessage(messages: IMessage[]): string {
    try {
      let logMessage: string = '';
      for (let i = 0; i < messages.length; i++) {
        const msg: IMessage = messages[i];
        if (typeof msg === 'object') {
          if (msg instanceof Error) {
            logMessage = logMessage + Logger.getErrorStr(msg) + ', ';
          } else {
            logMessage = logMessage + Logger.getObjectToJson(msg) + ', ';
          }
        } else if (typeof msg === 'string') {
          logMessage = logMessage + msg + ', ';
        } else if (typeof msg === 'boolean' || typeof msg === 'number' || typeof msg === 'bigint') {
          logMessage = logMessage + msg.toString() + ', ';
        }
      }
      if (logMessage.length >= 2) {
        logMessage = logMessage.substring(0, logMessage.length - 2);
      }
      return logMessage;
    } catch (err) {
      return messages.toString();
    }
  }

  private static getObjectToJson(obj: object, line: boolean = true): string {
    try {
      return JSON.stringify(obj);
    } catch (err) {
      return '';
    }
  }

  private static getErrorStr(error: Error, line: boolean = true): string {
    const errObj: Record<string, string | number> = {};
    errObj['name'] = error.name;
    errObj['code'] = (error as BusinessError)?.code ?? '';
    errObj['message'] = error.message;
    errObj['stack'] = error.stack ?? '';
    return JSON.stringify(errObj);
  }

  private static chunkString(str: string, size: number): string[] {
    const chunks: string[] = [];
    if (str.length === 0) {
      return chunks;
    }
    const len: number = Math.ceil(str.length / size);
    for (let i = 0; i < len; i++) {
      const start: number = i * size;
      const end: number = i === len - 1 ? str.length : (i + 1) * size;
      chunks.push(str.substring(start, end));
    }
    return chunks;
  }
}
