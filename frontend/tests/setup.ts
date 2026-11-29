import '@testing-library/jest-dom/vitest';
import { afterEach } from 'vitest';
import { cleanup } from '@solidjs/testing-library';

// The library registers its own cleanup only on first import, and with
// `isolate: false` that is once per worker, so later test files would inherit
// rendered components. Setup files run for every test file.
afterEach(cleanup);
