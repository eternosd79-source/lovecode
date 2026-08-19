const puppeteer = require('puppeteer');
const fs = require('fs');
const path = require('path');

const catalogData = [
    { path: "arbol/index.html" },
    { path: "agencia/index.html" },
    { path: "burbujas/index.html" },
    { path: "Boulevard_Pareja/index.html" },
    { path: "matrix/index.html" },
    { path: "latido/index.html" },
    { path: "osos/index.html" },
    { path: "unidos/index.html" },
    { path: "libro/index.html" },
    { path: "carta/index.html" },
    { path: "arcade/index.html" },
    { path: "codeheart/index.html" },
    { path: "cometa/index.html" },
    { path: "corazon/index.html" },
    { path: "corazon3d/index.html" },
    { path: "cristal/index.html" },
    { path: "cupido/index.html" },
    { path: "espacio/index.html" },
    { path: "estrellas/index.html" },
    { path: "flores/index.html" },
    { path: "formando/index.html" },
    { path: "galaxia/index.html" },
    { path: "gatos/index.html" },
    { path: "hacker/index.html" },
    { path: "jardin/index.html" },
    { path: "monitor/index.html" },
    { path: "neon/index.html" },
    { path: "poema/index.html" },
    { path: "ruleta/index.html" },
    { path: "ventana/index.html" },
    { path: "vibrante/index.html" }
];

(async () => {
    const browser = await puppeteer.launch();
    const page = await browser.newPage();
    
    // Set mobile viewport for thumbnails or desktop? The catalog card is small, so a desktop ratio is fine.
    await page.setViewport({ width: 800, height: 600 });
    
    for (let item of catalogData) {
        try {
            const url = `http://localhost:8080/${item.path}`;
            console.log(`Navigating to ${url}`);
            
            // Go to page
            await page.goto(url, { waitUntil: 'networkidle0', timeout: 20000 });
            
            // Wait a bit for animations
            await new Promise(r => setTimeout(r, 2000));
            
            // Try to bypass splash screens by clicking
            try {
                await page.click('body');
                await new Promise(r => setTimeout(r, 1500)); // wait for transitions
            } catch (e) {}

            const outPath = path.join(__dirname, '..', '..', item.path.replace('index.html', 'thumb.png'));
            console.log(`Saving screenshot to ${outPath}`);
            await page.screenshot({ path: outPath, type: 'png' });
        } catch (e) {
            console.error(`Error on ${item.path}:`, e);
        }
    }

    await browser.close();
    console.log("Done!");
})();
