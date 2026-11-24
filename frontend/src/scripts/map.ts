export interface LatLng {
  lat: number;
  lng: number;
}

// Venue coordinates, geocoded via OpenStreetMap Nominatim. The ceremony pin is
// Kulturen's entrance (Vita huset, Tegnérsplatsen 6), where guests arrive, not
// the spot in the garden where the ceremony is held.
export const CEREMONY: LatLng = { lat: 55.7045721, lng: 13.1965752 };
export const RECEPTION: LatLng = { lat: 55.7055359, lng: 13.1956671 };

// Walking path between the venues, from OpenStreetMap's foot router
// (routing.openstreetmap.de). It passes south of AF-borgen, which is the way we
// walk. Stored here so the site never calls the router at runtime.
// The venue pins are the endpoints so the drawn line meets the markers.
const WALKING_PATH: [number, number][] = [
  [55.704656, 13.196501],
  [55.704658, 13.196477],
  [55.704651, 13.196463],
  [55.704633, 13.196429],
  [55.704624, 13.196368],
  [55.70463, 13.196303],
  [55.704694, 13.196066],
  [55.704738, 13.195957],
  [55.704688, 13.195913],
  [55.704703, 13.195863],
  [55.704875, 13.195363],
  [55.704977, 13.19495],
  [55.704985, 13.194914],
  [55.705031, 13.194949],
  [55.705102, 13.194999],
  [55.70521, 13.195076],
  [55.70529, 13.195132],
  [55.705424, 13.195227],
  [55.705499, 13.19528],
  [55.705607, 13.195356],
];

export const WALKING_ROUTE: LatLng[] = [
  CEREMONY,
  ...WALKING_PATH.map(([lat, lng]) => ({ lat, lng })),
  RECEPTION,
];

/** Google Maps link that opens a single point as a place/search. */
export function googleMapsSearchUrl({ lat, lng }: LatLng): string {
  return `https://www.google.com/maps/search/?api=1&query=${lat}%2C${lng}`;
}

/** Google Maps walking directions between two points. */
export function googleMapsDirectionsUrl(from: LatLng, to: LatLng): string {
  return (
    `https://www.google.com/maps/dir/?api=1` +
    `&origin=${from.lat}%2C${from.lng}` +
    `&destination=${to.lat}%2C${to.lng}` +
    `&travelmode=walking`
  );
}
