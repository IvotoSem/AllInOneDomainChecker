#!/usr/bin/env bash

set -u

DOMAIN="${1:-}"

if [[ -z "$DOMAIN" ]]; then
  echo "Usage: $0 example.com"
  exit 1
fi

# Clean input:
# https://example.com/some/page -> example.com
DOMAIN="$(echo "$DOMAIN" | sed -E 's#^https?://##; s#/.*$##')"

section() {
  echo
  echo "== $1 =="
}

run_cmd() {
  local label="$1"
  shift

  echo
  echo "-- $label --"
  "$@" 2>/dev/null || echo "Failed or no result."
}

status_line() {
  local status="$1"
  local message="$2"

  case "$status" in
    OK)
      echo "[OK] $message"
      ;;
    WARN)
      echo "[WARN] $message"
      ;;
    INFO)
      echo "[INFO] $message"
      ;;
    FAIL)
      echo "[FAIL] $message"
      ;;
    *)
      echo "[$status] $message"
      ;;
  esac
}

echo "[+] Domain: $DOMAIN"

section "DNS"

run_cmd "NS records" dig +short NS "$DOMAIN"
run_cmd "A records" dig +short A "$DOMAIN"
run_cmd "WWW A records" dig +short A "www.$DOMAIN"
run_cmd "MX records" dig +short MX "$DOMAIN"
run_cmd "TXT records" dig +short TXT "$DOMAIN"
run_cmd "SOA record" dig +short SOA "$DOMAIN"

section "DNS interpretation"

NS_COUNT="$(dig +short NS "$DOMAIN" 2>/dev/null | wc -l)"
A_COUNT="$(dig +short A "$DOMAIN" 2>/dev/null | wc -l)"
WWW_A_COUNT="$(dig +short A "www.$DOMAIN" 2>/dev/null | wc -l)"
MX_COUNT="$(dig +short MX "$DOMAIN" 2>/dev/null | wc -l)"

if [[ "$NS_COUNT" -gt 0 ]]; then
  status_line "OK" "NS records found: $NS_COUNT"
else
  status_line "WARN" "No NS records found."
fi

if [[ "$A_COUNT" -gt 0 ]]; then
  status_line "OK" "A records found for root domain: $A_COUNT"
else
  status_line "WARN" "No A records found for root domain."
fi

if [[ "$WWW_A_COUNT" -gt 0 ]]; then
  status_line "OK" "A records found for www.$DOMAIN: $WWW_A_COUNT"
else
  status_line "INFO" "No direct A records found for www.$DOMAIN. It may still use CNAME or another setup."
fi

if [[ "$MX_COUNT" -gt 0 ]]; then
  status_line "OK" "MX records found: $MX_COUNT"
else
  status_line "INFO" "No MX records found. This may be fine if the domain does not use email."
fi

section "HTTP / HTTPS"

echo
echo "-- HTTP headers --"
curl -I -L --max-redirs 10 --connect-timeout 8 --max-time 20 "http://$DOMAIN" 2>/dev/null \
  | awk 'BEGIN{IGNORECASE=1} /^HTTP\/|^location:|^server:|^content-type:|^x-powered-by:/ {print}'

echo
echo "-- HTTPS headers --"
curl -I -L --max-redirs 10 --connect-timeout 8 --max-time 20 "https://$DOMAIN" 2>/dev/null \
  | awk 'BEGIN{IGNORECASE=1} /^HTTP\/|^location:|^server:|^content-type:|^x-powered-by:/ {print}'

echo
echo "-- Redirect summary --"
curl -s -L -o /dev/null \
  -w 'Final URL: %{url_effective}\nHTTP code: %{http_code}\nRedirects: %{num_redirects}\nTotal time: %{time_total}s\n' \
  --connect-timeout 8 \
  --max-time 20 \
  "http://$DOMAIN" 2>/dev/null

HTTP_CODE="$(curl -s -L -o /dev/null -w '%{http_code}' --connect-timeout 8 --max-time 20 "http://$DOMAIN" 2>/dev/null)"
FINAL_URL="$(curl -s -L -o /dev/null -w '%{url_effective}' --connect-timeout 8 --max-time 20 "http://$DOMAIN" 2>/dev/null)"
REDIRECTS="$(curl -s -L -o /dev/null -w '%{num_redirects}' --connect-timeout 8 --max-time 20 "http://$DOMAIN" 2>/dev/null)"
TOTAL_TIME="$(curl -s -L -o /dev/null -w '%{time_total}' --connect-timeout 8 --max-time 20 "http://$DOMAIN" 2>/dev/null)"

echo
echo "-- HTTP interpretation --"

case "$HTTP_CODE" in
  200)
    status_line "OK" "Website returns HTTP 200."
    ;;
  301|302|307|308)
    status_line "INFO" "Website redirects with HTTP $HTTP_CODE."
    ;;
  403)
    status_line "WARN" "Website returns HTTP 403 Forbidden."
    ;;
  404)
    status_line "WARN" "Website returns HTTP 404 Not Found."
    ;;
  500|502|503|504)
    status_line "WARN" "Server-side error detected: HTTP $HTTP_CODE."
    ;;
  520|521|522|523|524)
    status_line "WARN" "Cloudflare error detected: HTTP $HTTP_CODE."
    echo "       Cloudflare reached the domain, but there is likely a problem between Cloudflare and the origin server."
    ;;
  000)
    status_line "WARN" "Could not connect to the website."
    ;;
  *)
    status_line "INFO" "Final HTTP status: $HTTP_CODE."
    ;;
esac

if [[ "$REDIRECTS" =~ ^[0-9]+$ ]]; then
  if [[ "$REDIRECTS" -eq 0 ]]; then
    status_line "INFO" "No redirects detected."
  elif [[ "$REDIRECTS" -le 3 ]]; then
    status_line "OK" "Redirect count looks reasonable: $REDIRECTS"
  else
    status_line "WARN" "High redirect count detected: $REDIRECTS"
  fi
fi

if [[ -n "$FINAL_URL" ]]; then
  status_line "INFO" "Final URL: $FINAL_URL"
fi

if [[ -n "$TOTAL_TIME" ]]; then
  status_line "INFO" "Total request time: ${TOTAL_TIME}s"
fi

section "SSL"

SSL_INFO="$(echo | openssl s_client -servername "$DOMAIN" -connect "$DOMAIN:443" 2>/dev/null \
  | openssl x509 -noout -issuer -subject -dates 2>/dev/null)"

if [[ -n "$SSL_INFO" ]]; then
  echo "$SSL_INFO"

  SSL_END_DATE="$(echo "$SSL_INFO" | grep '^notAfter=' | sed 's/^notAfter=//')"

  if [[ -n "$SSL_END_DATE" ]]; then
    SSL_END_EPOCH="$(date -d "$SSL_END_DATE" +%s 2>/dev/null || echo "")"
    NOW_EPOCH="$(date +%s)"

    if [[ -n "$SSL_END_EPOCH" ]]; then
      DAYS_LEFT="$(( (SSL_END_EPOCH - NOW_EPOCH) / 86400 ))"

      echo
      echo "-- SSL interpretation --"

      if [[ "$DAYS_LEFT" -lt 0 ]]; then
        status_line "FAIL" "SSL certificate has expired."
      elif [[ "$DAYS_LEFT" -le 7 ]]; then
        status_line "WARN" "SSL certificate expires very soon: $DAYS_LEFT days left."
      elif [[ "$DAYS_LEFT" -le 30 ]]; then
        status_line "WARN" "SSL certificate expires soon: $DAYS_LEFT days left."
      else
        status_line "OK" "SSL certificate is valid for $DAYS_LEFT more days."
      fi
    fi
  fi
else
  status_line "WARN" "Could not read SSL certificate."
fi

section "Email basics"

SPF_RECORDS="$(dig +short TXT "$DOMAIN" 2>/dev/null | grep -i 'v=spf1' || true)"
DMARC_RECORDS="$(dig +short TXT "_dmarc.$DOMAIN" 2>/dev/null | grep -i 'v=DMARC1' || true)"

echo
echo "-- SPF --"
if [[ -n "$SPF_RECORDS" ]]; then
  echo "$SPF_RECORDS"
else
  echo "No SPF record found."
fi

echo
echo "-- DMARC --"
if [[ -n "$DMARC_RECORDS" ]]; then
  echo "$DMARC_RECORDS"
else
  echo "No DMARC record found."
fi

echo
echo "-- Email interpretation --"

SPF_COUNT="$(echo "$SPF_RECORDS" | grep -ci 'v=spf1' || true)"
DMARC_COUNT="$(echo "$DMARC_RECORDS" | grep -ci 'v=DMARC1' || true)"

if [[ "$SPF_COUNT" -eq 0 ]]; then
  status_line "WARN" "No SPF record found."
elif [[ "$SPF_COUNT" -eq 1 ]]; then
  status_line "OK" "One SPF record found."
else
  status_line "WARN" "Multiple SPF records found. This can break SPF validation."
fi

if [[ "$DMARC_COUNT" -eq 0 ]]; then
  status_line "INFO" "No DMARC record found."
elif [[ "$DMARC_COUNT" -eq 1 ]]; then
  status_line "OK" "One DMARC record found."
else
  status_line "WARN" "Multiple DMARC records found."
fi

section "WHOIS"

whois "$DOMAIN" 2>/dev/null \
  | grep -Ei 'Registrar:|Registry Expiry Date:|Registrar Registration Expiration Date:|Expiration Date:|Expiry Date:|Updated Date:|Creation Date:|Name Server:' \
  | sort -u \
  | head -n 30 || echo "WHOIS lookup failed."

section "Summary"

if [[ "$A_COUNT" -gt 0 ]]; then
  status_line "OK" "Root domain has A record."
else
  status_line "WARN" "Root domain has no A record."
fi

if [[ "$HTTP_CODE" == "200" ]]; then
  status_line "OK" "Website appears reachable."
elif [[ "$HTTP_CODE" =~ ^52[0-9]$ ]]; then
  status_line "WARN" "Website is behind Cloudflare but origin connectivity may be broken."
elif [[ "$HTTP_CODE" == "000" ]]; then
  status_line "WARN" "Website connection failed."
else
  status_line "INFO" "Website returned HTTP $HTTP_CODE."
fi

if [[ "$SPF_COUNT" -eq 1 ]]; then
  status_line "OK" "SPF looks present."
else
  status_line "WARN" "SPF may need attention."
fi

if [[ "$DMARC_COUNT" -eq 1 ]]; then
  status_line "OK" "DMARC looks present."
else
  status_line "INFO" "DMARC may need attention depending on email requirements."
fi
