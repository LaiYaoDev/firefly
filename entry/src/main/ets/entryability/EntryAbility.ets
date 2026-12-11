import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import fs from '@ohos.file.fs'
import {
  Logger,
  WebServer,
  type WebServerOptions,
} from '@firefly/core';
import { DataSource, setGlobalDataSource } from '@firefly/orm';
import { assembleFireflyServer, FireflyServerConfig } from '../server/FireflyServer';
import { AppModule } from '../modules/AppModule';
import { ProductRepository } from '../repositories/ProductRepository';
import { zlib } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';

const DOMAIN = 0x0000;

const TAG = 'WebServerApp'

/**
 * 校验路径是否是一个目录
 * @param path
 * @returns
 */
export function isExistsDirectory(path: string) {
  try {
    return fs.statSync(path).isDirectory();
  } catch (e) {
    if (e.code === 13900002) {
      return false;
    }
  }
  return false
}


export default class EntryAbility extends UIAbility {
  private webServer?: WebServer;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');

    this.startWebServer();
  }

  private async startWebServer(): Promise<void> {
    try {
      Logger.info(TAG, 'startWebServer')
      await this.unZipStaticAssets();

      const dataSource = new DataSource({
        context: this.context,
        databaseName: 'webserver.db',
      });
      await dataSource.initialize();
      setGlobalDataSource(dataSource);

      const productRepo = new ProductRepository(dataSource);
      await productRepo.init();

      const serverOptions: FireflyServerConfig = this.loadServerConfig();

      this.webServer = assembleFireflyServer(AppModule, serverOptions);

      this.webServer.use((req, res, next) => {
        Logger.info('[%{public}s] %{public}s', req.method, req.path);
        next();
      });

      await this.webServer.listen(undefined, undefined, () => {
        Logger.info('WebServer started on port ' + serverOptions.port);
        Logger.info('Swagger UI: http://' + serverOptions.host + ':' + serverOptions.port + serverOptions.swaggerPath);
      });
    } catch (err) {
      Logger.error('Failed to start WebServer: %{public}s', JSON.stringify(err));
    }
  }

  private loadServerConfig(): FireflyServerConfig {
    try {
      const uint8Array: Uint8Array = this.context.resourceManager.getRawFileContentSync('server.config.json');
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      const text: string = decoder.decodeToString(uint8Array);
      const config: FireflyServerConfig = JSON.parse(text) as FireflyServerConfig;

      if (config.staticAssetsRootPath) {
        config.staticAssetsRootPath = config.staticAssetsRootPath.replace('{{filesDir}}', this.context.filesDir);
      }

      return config;
    } catch (err) {
      Logger.error(TAG, 'Failed to load server config: ' + JSON.stringify(err));
      return {
        port: 8090,
        host: '0.0.0.0',
        staticAssetsRootPath: this.context.filesDir + '/dist',
        staticAssetsOptions: { index: 'index.html' },
      };
    }
  }

  async unZipStaticAssets() {
    try {
      Logger.info(TAG, 'unZipStaticAssets start ====')
      const context = this.context;
      const inFileName = 'dist.zip';
      const zipFilePath = context.filesDir + "/dist.zip";
      const outFilePath = context.filesDir;
      // 获取压缩的资源文件
      let uint8 = await context.resourceManager.getRawFileContent(inFileName);
      let file = fs.openSync(zipFilePath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE);
      // 将压缩静态资源写入到沙箱filesDir目录下
      await fs.write(file.fd, uint8.buffer, { length: uint8.length });
      fs.closeSync(file);
      if (isExistsDirectory(outFilePath + '/dist')) {
        await fs.rmdir(outFilePath + '/dist')
        Logger.info(TAG, 'unZipStaticAssets rmdir dist');
      }
      // 解压filesDir压缩的文件
      await zlib.decompressFile(zipFilePath, outFilePath);
      // 移除压缩文件
      await fs.unlink(zipFilePath);

      Logger.info(TAG, 'unZipStaticAssets :' + inFileName);
    } catch (err) {
      Logger.error(TAG, 'unZipStaticAssets error: ' + JSON.stringify(err));
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
    this.webServer?.close();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
