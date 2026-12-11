import { describe, it, expect } from '@ohos/hypium';
import { MetricsCollector } from '../main/ets/core/metrics/MetricsCollector';

export default function metricsCollectorTest() {
  describe('MetricsCollector', () => {
    it('should count and render counter metrics', 0, () => {
      const metrics: MetricsCollector = new MetricsCollector();
      metrics.counter('http_requests_total', { method: 'GET', status: '200' });
      metrics.counter('http_requests_total', { method: 'GET', status: '200' });
      metrics.counter('http_requests_total', { method: 'POST', status: '201' });

      const output: string = metrics.render();
      expect(output.indexOf('http_requests_total{method="GET",status="200"} 2')).assertLarger(0);
      expect(output.indexOf('http_requests_total{method="POST",status="201"} 1')).assertLarger(0);
    });

    it('should set and render gauge metrics', 0, () => {
      const metrics: MetricsCollector = new MetricsCollector();
      metrics.gauge('active_connections', 5);
      metrics.gauge('active_connections', 3);

      const output: string = metrics.render();
      expect(output.indexOf('active_connections 3')).assertLarger(0);
    });

    it('should record histogram buckets', 0, () => {
      const metrics: MetricsCollector = new MetricsCollector([10, 50, 100]);
      metrics.histogram('http_request_duration_ms', 25, { method: 'GET' });
      metrics.histogram('http_request_duration_ms', 75, { method: 'GET' });

      const output: string = metrics.render();
      expect(output.indexOf('http_request_duration_ms_bucket{method="GET",le="10"} 0')).assertLarger(0);
      expect(output.indexOf('http_request_duration_ms_bucket{method="GET",le="50"} 1')).assertLarger(0);
      expect(output.indexOf('http_request_duration_ms_bucket{method="GET",le="100"} 2')).assertLarger(0);
      expect(output.indexOf('http_request_duration_ms_bucket{method="GET",le="+Inf"} 2')).assertLarger(0);
    });

    it('should escape label values', 0, () => {
      const metrics: MetricsCollector = new MetricsCollector();
      metrics.counter('test_total', { path: '/a"b\nc' });
      const output: string = metrics.render();
      expect(output.indexOf('path="/a\\"b\\nc"')).assertLarger(0);
    });

    it('should render empty output when no metrics', 0, () => {
      const metrics: MetricsCollector = new MetricsCollector();
      expect(metrics.render().length).assertEqual(0);
    });
  });
}
