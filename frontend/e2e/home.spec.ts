import { test, expect } from '@playwright/test';

test('landing page renders the hero with names and date', async ({ page }) => {
  await page.goto('/');
  await expect(page.locator('.hero__names')).toHaveText('Carla & Fróði');
  await expect(page.locator('.hero__date')).toContainText('2027');
  await expect(page.locator('.hero')).not.toContainText(/coming soon|kommer snart/i);
});

test('site is marked noindex', async ({ page }) => {
  await page.goto('/');
  await expect(page.locator('meta[name="robots"]')).toHaveAttribute(
    'content',
    /noindex/,
  );
});

test('all content sections are present', async ({ page }) => {
  await page.goto('/');
  for (const id of ['#welcome', '#location', '#schedule', '#dress', '#speeches', '#toastmasters', '#language', '#gifts', '#contact']) {
    await expect(page.locator(id)).toBeAttached();
  }
});

test('toastmasters section names them and links their address', async ({ page }) => {
  await page.goto('/en');

  const section = page.locator('#toastmasters');

  await expect(section).toContainText('Siri Andersson');
  await expect(section).toContainText('Tobias Gummeson');
  await expect(section.locator('a[href="mailto:toast@carlaochfrodi.wedding"]')).toHaveText('toast@carlaochfrodi.wedding');
  await expect(page.locator('#contact a[href="mailto:toast@carlaochfrodi.wedding"]')).toHaveCount(1);
});

test('speeches section asks for texts by the deadline', async ({ page }) => {
  await page.goto('/en');

  await expect(page.locator('#speeches')).toContainText('by 1 March 2027');
});

test('schedule lists the day in order', async ({ page }) => {
  await page.goto('/en');

  const times = await page.locator('#schedule .schedule__time').allTextContents();

  expect(times).toEqual(['approx. 14:45', '15:00', '16:00', '17:00–20:00', 'from 20:00']);
});

test('speeches section lists the equipment at the venue', async ({ page }) => {
  await page.goto('/en');

  await expect(page.locator('#speeches')).toContainText('a Nord keyboard');
});

test('honeymoon help opens a note pointing to the toastmasters', async ({ page }) => {
  await page.goto('/en');
  const note = page.locator('#honeymoon-note');
  await expect(note).toBeHidden();

  await page.locator('#gifts').getByRole('button', { name: 'a contribution to our honeymoon to Italy' }).click();

  await expect(note).toBeVisible();
  await expect(note.locator('a[href="mailto:toast@carlaochfrodi.wedding"]')).toHaveText('toast@carlaochfrodi.wedding');
});

test('venue cards show the street address without postcode', async ({ page }) => {
  await page.goto('/en');

  const addresses = await page.locator('#location .venue-addr').allTextContents();

  expect(addresses).toEqual(['Entrance: Tegnérsplatsen 6', 'Sandgatan 2']);
});

test('phone numbers use the international format outside Swedish', async ({ page }) => {
  await page.goto('/en');
  const english = await page.locator('#contact a[href^="tel:"]').allTextContents();
  await page.goto('/');
  const swedish = await page.locator('#contact a[href^="tel:"]').allTextContents();

  expect(english).toEqual(['+46 79 356 60 68', '+46 73 322 08 82']);
  expect(swedish).toEqual(['+46 79-356 60 68', '+46 73-322 08 82']);
  await expect(page.locator('#contact a[href="tel:+46793566068"]')).toHaveCount(1);
});

test('honeymoon note also opens from the keyboard', async ({ page }) => {
  await page.goto('/en');
  const trigger = page.locator('#gifts').getByRole('button', { name: 'a contribution to our honeymoon to Italy' });

  for (const key of ['Enter', 'Space']) {
    await page.keyboard.press('Escape');
    await trigger.focus();

    await page.keyboard.press(key);

    await expect(page.locator('#honeymoon-note')).toBeVisible();
  }
});
