# caritech.net

The company website for Caritech Solutions Inc. Plain pages in `site/`: no build step, no cookies, no tracking, no scripts.

Install or update on the web server (behind Nginx Proxy Manager):

    curl -fsSL https://raw.githubusercontent.com/caritechsolutions/caritech-website/main/install.sh | sudo bash

The script copies `site/` to `/var/www/html/caritech`, adds an nginx site for caritech.net on port 80, checks the
configuration before reloading, and removes its own change if nginx rejects it. Other sites are not touched.

The typeface is Archivo, under the SIL Open Font License (`site/fonts/OFL.txt`).
