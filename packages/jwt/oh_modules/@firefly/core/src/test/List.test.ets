import decoratorsTest from './Decorators.test';
import routerTest from './Router.test';
import httpParserTest from './HttpParser.test';
import fileUploaderTest from './FileUploader.test';
import metricsCollectorTest from './MetricsCollector.test';

export default function testsuite() {
  decoratorsTest();
  routerTest();
  httpParserTest();
  fileUploaderTest();
  metricsCollectorTest();
}
