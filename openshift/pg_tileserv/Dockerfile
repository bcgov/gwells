# nginx in front of pg_tileserv, caching tiles (nginx.conf). Built by the
# tilecache job in .github/workflows/openshift-build.yaml.
FROM registry.access.redhat.com/ubi9/nginx-126:1796906377
COPY nginx.conf /etc/nginx/nginx.conf
CMD ["nginx", "-g", "daemon off;"]
