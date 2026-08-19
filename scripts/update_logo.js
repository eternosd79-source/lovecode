const fs = require('fs');
const files = ['como-funciona.html', 'cookies.html', 'index.html', 'personalizar.html', 'preguntas-frecuentes.html', 'privacidad.html', 'terminos.html'];

files.forEach(f => {
    let c = fs.readFileSync(f, 'utf8');
    c = c.replace(/<div class=\"logo\">\s*<i class=\"fa-solid fa-heart\"[^>]*><\/i>/g, 
        '<div class="logo">\n            <img src="logo.png" alt="CorazónCódigo" style="width: 28px; height: 28px; border-radius: 8px; box-shadow: 0 0 12px rgba(233, 30, 140, 0.4); object-fit: cover;">');
    fs.writeFileSync(f, c);
    console.log('Updated ' + f);
});
