/** Parse optional lat/lng from a request body. Returns nulls when absent; throws-friendly error string when invalid. */
export type GeoCoords = { latitude: number | null; longitude: number | null };

export function parseOptionalCoords(body: any): { ok: true; coords: GeoCoords } | { ok: false; error: string } {
  const latRaw = body?.latitude ?? body?.lat;
  const lngRaw = body?.longitude ?? body?.lng ?? body?.lon;
  const latEmpty = latRaw === undefined || latRaw === null || latRaw === '';
  const lngEmpty = lngRaw === undefined || lngRaw === null || lngRaw === '';

  if (latEmpty && lngEmpty) {
    return { ok: true, coords: { latitude: null, longitude: null } };
  }
  if (latEmpty || lngEmpty) {
    return { ok: false, error: 'Both latitude and longitude are required when providing coordinates.' };
  }

  const latitude = Number(latRaw);
  const longitude = Number(lngRaw);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
    return { ok: false, error: 'latitude and longitude must be valid numbers.' };
  }
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    return { ok: false, error: 'latitude/longitude out of range.' };
  }
  return { ok: true, coords: { latitude, longitude } };
}

export function coordsPayload(row: { latitude?: number | null; longitude?: number | null }) {
  const lat = row?.latitude;
  const lng = row?.longitude;
  if (lat == null || lng == null || !Number.isFinite(Number(lat)) || !Number.isFinite(Number(lng))) {
    return { latitude: null, longitude: null };
  }
  return { latitude: Number(lat), longitude: Number(lng) };
}
