export interface MetricLabels {
  method?: string;
  status?: string;
  route?: string;
  event?: string;
  le?: string;
}

export class MetricsCollector {
  private counters: Map<string, number>;
  private gauges: Map<string, number>;
  private histograms: Map<string, Map<string, number>>; // name -> bucketKey -> count
  private defaultBuckets: number[];

  constructor(defaultBuckets?: number[]) {
    this.counters = new Map();
    this.gauges = new Map();
    this.histograms = new Map();
    this.defaultBuckets = defaultBuckets || [5, 10, 25, 50, 100, 250, 500, 1000];
  }

  counter(name: string, labels: MetricLabels = {}, value: number = 1): void {
    const key: string = this.formatKey(name, labels);
    const current: number = this.counters.get(key) || 0;
    this.counters.set(key, current + value);
  }

  gauge(name: string, value: number, labels: MetricLabels = {}): void {
    const key: string = this.formatKey(name, labels);
    this.gauges.set(key, value);
  }

  histogram(name: string, value: number, labels: MetricLabels = {}, buckets?: number[]): void {
    const bucketValues: number[] = buckets || this.defaultBuckets;
    const baseLabels: MetricLabels = this.copyLabels(labels);

    const histKey: string = this.formatKey(name, baseLabels);
    let bucketsMap: Map<string, number> | undefined = this.histograms.get(histKey);
    if (!bucketsMap) {
      bucketsMap = new Map();
      this.histograms.set(histKey, bucketsMap);
    }

    for (let i = 0; i < bucketValues.length; i++) {
      const le: string = String(bucketValues[i]);
      if (value <= bucketValues[i]) {
        const bucketKey: string = this.formatKey(name, this.withLe(baseLabels, le));
        const current: number = bucketsMap.get(bucketKey) || 0;
        bucketsMap.set(bucketKey, current + 1);
      }
    }
    // +Inf bucket
    const infKey: string = this.formatKey(name, this.withLe(baseLabels, '+Inf'));
    const infCurrent: number = bucketsMap.get(infKey) || 0;
    bucketsMap.set(infKey, infCurrent + 1);
  }

  render(): string {
    const lines: string[] = [];
    this.renderCounters(lines);
    this.renderGauges(lines);
    this.renderHistograms(lines);
    return lines.join('\n');
  }

  private renderCounters(lines: string[]): void {
    if (this.counters.size === 0) {
      return;
    }
    lines.push('# HELP http_requests_total Total HTTP requests');
    lines.push('# TYPE http_requests_total counter');
    this.counters.forEach((value, key) => {
      lines.push(key + ' ' + value);
    });
  }

  private renderGauges(lines: string[]): void {
    if (this.gauges.size === 0) {
      return;
    }
    lines.push('# HELP active_connections Active TCP connections');
    lines.push('# TYPE active_connections gauge');
    this.gauges.forEach((value, key) => {
      lines.push(key + ' ' + value);
    });
  }

  private renderHistograms(lines: string[]): void {
    if (this.histograms.size === 0) {
      return;
    }
    lines.push('# HELP http_request_duration_ms HTTP request duration in milliseconds');
    lines.push('# TYPE http_request_duration_ms histogram');
    this.histograms.forEach((bucketsMap) => {
      const sortedKeys: string[] = Array.from(bucketsMap.keys()).sort((a, b) => {
        const leA: string = this.extractLe(a);
        const leB: string = this.extractLe(b);
        if (leA === '+Inf') return 1;
        if (leB === '+Inf') return -1;
        return Number(leA) - Number(leB);
      });
      for (let i = 0; i < sortedKeys.length; i++) {
        const key: string = sortedKeys[i];
        lines.push(key + ' ' + (bucketsMap.get(key) || 0));
      }
    });
  }

  private extractLe(key: string): string {
    const match: RegExpExecArray | null = /le="([^"]+)"/.exec(key);
    return match ? match[1] : '0';
  }

  private copyLabels(labels: MetricLabels): MetricLabels {
    const result: MetricLabels = {};
    if (labels.method !== undefined) {
      result.method = labels.method;
    }
    if (labels.status !== undefined) {
      result.status = labels.status;
    }
    if (labels.route !== undefined) {
      result.route = labels.route;
    }
    if (labels.event !== undefined) {
      result.event = labels.event;
    }
    return result;
  }

  private withLe(labels: MetricLabels, le: string): MetricLabels {
    const result: MetricLabels = this.copyLabels(labels);
    result.le = le;
    return result;
  }

  private formatKey(name: string, labels: MetricLabels): string {
    const labelStrs: string[] = [];
    const labelsObj: ESObject = labels as ESObject;
    const keys: string[] = Object.keys(labelsObj);
    for (let i = 0; i < keys.length; i++) {
      const k: string = keys[i];
      const v: ESObject = labelsObj[k];
      if (typeof v === 'string') {
        labelStrs.push(k + '="' + this.escapeLabel(v) + '"');
      }
    }
    if (labelStrs.length === 0) {
      return name;
    }
    return name + '{' + labelStrs.join(',') + '}';
  }

  private escapeLabel(value: string): string {
    return value.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n');
  }
}
