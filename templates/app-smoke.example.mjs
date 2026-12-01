// Optional app-specific smoke steps for templates/app-ci.yml.
//
// The workflow runs its generic checks (page renders, no uncaught JS errors,
// screenshot) and then, if this file exists at tests/app-smoke.mjs in your repo,
// calls the default export with the Playwright page.
//
// Copy it there and edit:
//   mkdir -p tests && cp templates/app-smoke.example.mjs tests/app-smoke.mjs
//
// Exporting nothing, or removing the file, is fine: the generic checks still run.

/**
 * @param {import('playwright').Page} page
 */
export default async function (page) {
  // Fail fast with a clear message if the app did not mount.
  await page.waitForSelector('main', { timeout: 15000 })

  // Drive the app the way a user would. Adjust to your markup.
  const input = page.locator('input[type="text"], textarea').first()
  if (await input.count()) {
    await input.fill('smoke test')
    const submit = page.locator('button[type="submit"], button').first()
    if (await submit.count()) {
      await submit.click()
      await page.waitForTimeout(500)
    }
  }

  // Assert something is on screen after the interaction.
  const text = await page.locator('body').innerText()
  if (!text.trim()) throw new Error('the page went blank after the interaction')

  // The screenshot is taken by the workflow after this returns.
}
