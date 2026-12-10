# nginx 1.28.3 (el9 baseline) with the OpenTelemetry nginx module.
#
# Same build recipe as the plain nginx bundle (static OpenSSL 3 / PCRE2 / zlib,
# glibc 2.34) plus --with-compat and the module compiled against the exact
# configured source tree. The module is shipped as a dynamic .so together with
# the shared libraries it needs (protobuf/curl), with rpath $ORIGIN/../lib.
ARG BASE_IMAGE=rockylinux:9

FROM ${BASE_IMAGE} AS build
ARG NGINX_VERSION=1.28.3
ARG OPENSSL_VERSION=3.0.16
ARG PCRE2_VERSION=10.44
ARG ZLIB_VERSION=1.3.1
ARG OTEL_CPP_VERSION=v1.18.0
ARG CONTRIB_COMMIT=60042e2e5a29167b6541c39bd19ca5b365ace6c2

RUN dnf install -y --setopt=install_weak_deps=False \
      gcc gcc-c++ make perl-interpreter perl-core tar xz git cmake \
      openssl-devel pcre2-devel zlib-devel libcurl-devel \
    && dnf clean all

# Static dependencies for nginx (identical flags to the plain el9 bundle).
RUN mkdir -p /src && cd /src \
 && curl -fsSLO "https://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz" \
 && curl -fsSLO "https://www.openssl.org/source/openssl-${OPENSSL_VERSION}.tar.gz" \
 && curl -fsSLO "https://github.com/PCRE2Project/pcre2/releases/download/pcre2-${PCRE2_VERSION}/pcre2-${PCRE2_VERSION}.tar.gz" \
 && curl -fsSLO "https://github.com/madler/zlib/releases/download/v${ZLIB_VERSION}/zlib-${ZLIB_VERSION}.tar.gz" \
 && for f in nginx openssl pcre2 zlib; do tar xzf "$f"*.tar.gz; done

RUN cd "/src/nginx-${NGINX_VERSION}" \
 && ./configure \
      --prefix=/opt/nginx \
      --with-compat \
      --with-http_ssl_module \
      --with-http_v2_module \
      --with-http_realip_module \
      --with-http_stub_status_module \
      --with-threads \
      --with-openssl="../openssl-${OPENSSL_VERSION}" \
      --with-openssl-opt='no-shared no-tests' \
      --with-pcre="../pcre2-${PCRE2_VERSION}" \
      --with-pcre-jit \
      --with-zlib="../zlib-${ZLIB_VERSION}" \
 && make -j"$(nproc)"

# protobuf: Rocky 9 base repos do not ship it; build a static copy for both
# opentelemetry-cpp and the nginx module.
RUN mkdir -p /src && cd /src \
 && curl -fsSLO https://github.com/protocolbuffers/protobuf/releases/download/v21.12/protobuf-cpp-3.21.12.tar.gz \
 && tar xzf protobuf-cpp-3.21.12.tar.gz \
 && cmake -S protobuf-3.21.12 -B protobuf-build \
      -DCMAKE_BUILD_TYPE=Release \
      -Dprotobuf_BUILD_TESTS=OFF -Dprotobuf_BUILD_SHARED_LIBS=OFF \
      -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
      -DCMAKE_INSTALL_PREFIX=/opt/protobuf \
 && cmake --build protobuf-build -j"$(nproc)" \
 && cmake --install protobuf-build

# opentelemetry-cpp: static, PIC, OTLP/HTTP only.
RUN git clone --depth 1 --recurse-submodules --shallow-submodules \
      --branch "${OTEL_CPP_VERSION}" \
      https://github.com/open-telemetry/opentelemetry-cpp.git /src/otel-cpp \
 && cmake -S /src/otel-cpp -B /src/otel-cpp/build \
      -DCMAKE_BUILD_TYPE=Release \
      -DWITH_OTLP_HTTP=ON -DWITH_OTLP_GRPC=OFF \
      -DWITH_PROMETHEUS=OFF -DWITH_ELASTICSEARCH=OFF \
      -DBUILD_TESTING=OFF -DWITH_EXAMPLES=OFF -DWITH_FUNC_TESTS=OFF \
      -DOPENTELEMETRY_INSTALL=ON -DCMAKE_CXX_STANDARD=17 \
      -DBUILD_SHARED_LIBS=OFF -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
      -DCMAKE_PREFIX_PATH=/opt/protobuf \
 && cmake --build /src/otel-cpp/build -j"$(nproc)" \
 && cmake --install /src/otel-cpp/build --prefix /opt/otel-cpp

# Module against the nginx tree configured above (same signature as the binary).
COPY nginx.cmake /patch/nginx.cmake
RUN git clone https://github.com/open-telemetry/opentelemetry-cpp-contrib.git /src/contrib \
 && cd /src/contrib && git checkout "${CONTRIB_COMMIT}" \
 && cp /patch/nginx.cmake instrumentation/nginx/nginx.cmake \
 && sed -i 's/^add_dependencies(otel_ngx_module project_nginx)/if (NOT DEFINED NGINX_SOURCE_DIR)\n  add_dependencies(otel_ngx_module project_nginx)\nendif()/' instrumentation/nginx/CMakeLists.txt \
 && cmake -S instrumentation/nginx -B /src/otel-nginx \
      -DCMAKE_BUILD_TYPE=Release \
      -DNGINX_WITH_COMPAT=ON \
      -DNGINX_VERSION="${NGINX_VERSION}" \
      -DNGINX_SOURCE_DIR="/src/nginx-${NGINX_VERSION}" \
      -DCMAKE_PREFIX_PATH="/opt/otel-cpp;/opt/protobuf" \
      -DCMAKE_INSTALL_PREFIX=/opt/otel-nginx \
      -DCMAKE_SHARED_LINKER_FLAGS="-Wl,-rpath,\$ORIGIN/../lib" \
 && cmake --build /src/otel-nginx -j"$(nproc)" \
 && cmake --install /src/otel-nginx

# Bundle: nginx binary + module + non-base shared libraries.
RUN OUT="/out/nginx-${NGINX_VERSION}-el9-otel" \
 && mkdir -p "$OUT/sbin" "$OUT/conf" "$OUT/modules" "$OUT/lib" \
 && cp "/src/nginx-${NGINX_VERSION}/objs/nginx" "$OUT/sbin/nginx" \
 && cp "/src/nginx-${NGINX_VERSION}/conf/mime.types" "$OUT/conf/mime.types" \
 && cp /opt/otel-nginx/otel_ngx_module.so "$OUT/modules/otel_ngx_module.so" \
 && chmod 755 "$OUT/sbin/nginx" \
 && for bin in "$OUT/sbin/nginx" "$OUT/modules/otel_ngx_module.so"; do \
      ldd "$bin" | awk '{print $3}' | while read -r lib; do \
        [ -f "$lib" ] || continue; \
        case "$(basename "$lib")" in \
          libc.so.*|libm.so.*|libpthread.so.*|libdl.so.*|librt.so.*|libstdc++.so.*|libgcc_s.so.*|ld-linux*|libcrypt.so.*) continue;; \
        esac; \
        cp -L "$lib" "$OUT/lib/"; \
      done; \
    done \
 && printf 'nginx %s with OpenTelemetry nginx module (OTLP/HTTP).\nBuilt on Rocky Linux 9 (glibc 2.34), static OpenSSL/PCRE2/zlib, --with-compat.\nLoad with: load_module modules/otel_ngx_module.so;\n' \
      "${NGINX_VERSION}" > "$OUT/README-otel.txt" \
 && cp /src/nginx-${NGINX_VERSION}/LICENSE "$OUT/LICENSE" \
 && tar -czf "/out/nginx-${NGINX_VERSION}-el9-otel.tar.gz" -C /out "nginx-${NGINX_VERSION}-el9-otel" \
 && ls -la /out

FROM scratch AS export
COPY --from=build /out/ /
