import { HttpRequest, HttpResponse, StaticAssetsOptions } from './Types';
import { fileIo } from '@kit.CoreFileKit';
import { logLibrary } from '@kit.PerformanceAnalysisKit';
import { Logger } from '../common/Logger';

const DEFAULT_OPTIONS: StaticAssetsOptions = {
  prefix: '',
  index: 'index.html',
  maxAge: 0,
};

export class StaticAssets {
  private rootPath: string;
  private options: StaticAssetsOptions;

  constructor(rootPath: string, options?: Partial<StaticAssetsOptions>) {
    this.rootPath = rootPath;
    this.options = { prefix: DEFAULT_OPTIONS.prefix, index: DEFAULT_OPTIONS.index, maxAge: DEFAULT_OPTIONS.maxAge };
    if (options) {
      if (options.prefix !== undefined) this.options.prefix = options.prefix;
      if (options.index !== undefined) this.options.index = options.index;
      if (options.maxAge !== undefined) this.options.maxAge = options.maxAge;
    }
  }

  async serve(req: HttpRequest, res: HttpResponse): Promise<boolean> {
    Logger.info('StaticAssets req.path = ' + req.path)
    const prefix: string = this.options.prefix || '';
    Logger.info('StaticAssets prefix = ' + prefix)
    if (!req.path.startsWith(prefix)) {
      return false;
    }

    let relativePath: string = req.path.substring(prefix.length);
    Logger.info('StaticAssets relativePath = ' +  relativePath)
    if (relativePath.startsWith('/')) {
      relativePath = relativePath.substring(1);
    }

    let filePath: string = this.rootPath + '/' + relativePath;
    Logger.info('StaticAssets filePath = ' +  filePath)
    try {
      const stat: fileIo.Stat = fileIo.statSync(filePath);
      if (stat.isDirectory()) {
        const indexFile: string | boolean = this.options.index || false;
        if (indexFile && typeof indexFile === 'string') {
          filePath = filePath + '/' + indexFile;
        } else {
          return false;
        }
      }

      const fileSize: number = stat.size;
      Logger.info('StaticAssets fileSize = ' +  fileSize)
      const fd: fileIo.File = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY);
      const fileBuffer: ArrayBuffer = new ArrayBuffer(fileSize);
      fileIo.readSync((fd as ESObject).fd, fileBuffer, { length: fileSize });
      fileIo.closeSync((fd as ESObject).fd);

      const ext: string = this.getExtension(filePath);
      const mime: string = MIME_MAP[ext] || 'application/octet-stream';

      res.statusCode = 200;
      res.headers['Content-Type'] = mime;
      if ((this.options.maxAge || 0) > 0) {
        res.headers['Cache-Control'] = 'max-age=' + String(this.options.maxAge);
      }
      res.body = fileBuffer;
      return true;
    } catch (err) {
      return false;
    }
  }

  private getExtension(filePath: string): string {
    const idx: number = filePath.lastIndexOf('.');
    if (idx < 0) {
      return '';
    }
    return filePath.substring(idx + 1).toLowerCase();
  }
}

const MIME_MAP: Record<string, string> = {
  'html': 'text/html; charset=utf-8',
  'htm': 'text/html; charset=utf-8',
  'css': 'text/css; charset=utf-8',
  'js': 'application/javascript; charset=utf-8',
  'json': 'application/json; charset=utf-8',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'svg': 'image/svg+xml',
  'ico': 'image/x-icon',
  'txt': 'text/plain; charset=utf-8',
  'pdf': 'application/pdf',
  'mp4': 'video/mp4',
  'webm': 'video/webm',
};
