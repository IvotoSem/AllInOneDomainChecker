Very simple checker for domains, such as SSL status, current NS, MX, and A records. The idea is to not use separate commands over and over again, just a single one which outputs everything that is needed for basic troubleshooting. An example output would be:

checker example.com

[+] Domain: example.com

== DNS ==

-- NS records --
hera.ns.cloudflare.com.
elliott.ns.cloudflare.com.

-- A records --
172.66.147.243
104.20.23.154

-- WWW A records --
172.66.147.243
104.20.23.154

-- MX records --
0 .

-- TXT records --
"v=spf1 -all"
"_k2n1y4vw3qtb4skdx9e7dxt97qrmmq9"

-- SOA record --
elliott.ns.cloudflare.com. dns.cloudflare.com. 2401773869 10000 2400 604800 1800

== DNS interpretation ==
[OK] NS records found: 2
[OK] A records found for root domain: 2
[OK] A records found for www.example.com: 2
[OK] MX records found: 1

== HTTP / HTTPS ==

-- HTTP headers --
HTTP/1.1 200 OK

-- HTTPS headers --
HTTP/2 200 
content-type: text/html
server: cloudflare

-- Redirect summary --
Final URL: http://example.com/
HTTP code: 200
Redirects: 0
Total time: 0.026869s

-- HTTP interpretation --
[OK] Website returns HTTP 200.
[INFO] No redirects detected.
[INFO] Final URL: http://example.com/
[INFO] Total request time: 0.026541s

== SSL ==
issuer=C = US, O = "CLOUDFLARE, INC.", CN = Cloudflare TLS Issuing ECC CA 1
subject=CN = example.com
notBefore=Apr  2 21:18:57 2026 GMT
notAfter=Jul  1 21:24:46 2026 GMT

-- SSL interpretation --
[OK] SSL certificate is valid for 62 more days.

== Email basics ==

-- SPF --
"v=spf1 -all"

-- DMARC --
"v=DMARC1;p=reject;sp=reject;adkim=s;aspf=s"

-- Email interpretation --
[OK] One SPF record found.
[OK] One DMARC record found.

== WHOIS ==
   Creation Date: 1995-08-14T04:00:00Z
   Name Server: ELLIOTT.NS.CLOUDFLARE.COM
   Name Server: HERA.NS.CLOUDFLARE.COM
   Registrar: RESERVED-Internet Assigned Numbers Authority
   Registry Expiry Date: 2026-08-13T04:00:00Z
   Updated Date: 2026-01-16T18:26:50Z

== Summary ==
[OK] Root domain has A record.
[OK] Website appears reachable.
[OK] SPF looks present.
[OK] DMARC looks present.
