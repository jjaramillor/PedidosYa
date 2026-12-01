export interface Coordinates {
  latitude: number;
  longitude: number;
}

export function validCoordinates(point: Coordinates) {
  return (
    typeof point.latitude === 'number' &&
    typeof point.longitude === 'number' &&
    Number.isFinite(point.latitude) &&
    Number.isFinite(point.longitude) &&
    Math.abs(point.latitude) <= 90 &&
    Math.abs(point.longitude) <= 180
  );
}

/** Email-scoped deadlines survive changing the login form, without persisting personal data. */
export class OtpCooldown {
  private deadlines = new Map<string, number>();
  constructor(private now = () => Date.now()) {}
  remaining(email: string) {
    return Math.max(
      0,
      Math.ceil(((this.deadlines.get(email.trim().toLowerCase()) || 0) - this.now()) / 1000),
    );
  }
  sent(email: string, seconds: number) {
    this.deadlines.set(email.trim().toLowerCase(), this.now() + seconds * 1000);
  }
}

export interface CoverageResult extends Coordinates {
  name: string;
}
export function currentCoverage(result: CoverageResult | null, point: Coordinates) {
  return validCoordinates(point) &&
    result?.latitude === point.latitude &&
    result.longitude === point.longitude
    ? result.name
    : '';
}
