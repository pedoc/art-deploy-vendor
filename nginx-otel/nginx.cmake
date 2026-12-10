include(ExternalProject)

# Replacement for opentelemetry-cpp-contrib instrumentation/nginx/nginx.cmake.
#
# Upstream always downloads vanilla nginx and configures it with only --with-compat,
# which makes the module ABI depend on vanilla nginx's configure signature. Here
# NGINX_SOURCE_DIR points at the nginx source tree configured by our own build
# (same flags as the shipped binary), so the module is compiled against exactly
# the same ngx_auto_config.h / ngx_auto_headers.h.

if (DEFINED NGINX_SOURCE_DIR)
  message(STATUS "nginx: using preconfigured source tree ${NGINX_SOURCE_DIR}")
  set(NGINX_DIR "${NGINX_SOURCE_DIR}")
else()
  if (NOT NGINX_VERSION)
    find_program(NGINX_BIN nginx REQUIRED)
    execute_process(COMMAND ${NGINX_BIN} -v
      ERROR_VARIABLE NGINX_VERSION_STRING
    )
    string(REGEX MATCH "[0-9]+\\.[0-9]+\\.[0-9]+" NGINX_VER ${NGINX_VERSION_STRING})
  else()
    set(NGINX_VER "${NGINX_VERSION}")
  endif()

  set(NGINX_VERSION ${NGINX_VER} CACHE STRING "Nginx version to compile against")
  message(STATUS "nginx: using version ${NGINX_VERSION}")

  option(NGINX_WITH_COMPAT "Enable --with-compat for the nginx module" ON)

  if (NGINX_WITH_COMPAT)
    message(STATUS "nginx: --with-compat enabled")
    set(NGINX_CONFIGURE_ARGS "--with-compat")
  else()
    message(STATUS "nginx: --with-compat disabled")
  endif()

  ExternalProject_Add(project_nginx
    URL "http://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz"
    PREFIX "nginx"
    BUILD_IN_SOURCE 1
    CONFIGURE_COMMAND ./configure ${NGINX_CONFIGURE_ARGS}
    BUILD_COMMAND ""
    INSTALL_COMMAND ""
  )

  set(NGINX_DIR "${CMAKE_BINARY_DIR}/nginx/src/project_nginx")
endif()

set(NGINX_INCLUDE_DIRS
  ${NGINX_DIR}/objs
  ${NGINX_DIR}/src/core
  ${NGINX_DIR}/src/os/unix
  ${NGINX_DIR}/src/event
  ${NGINX_DIR}/src/http
  ${NGINX_DIR}/src/http/modules
  ${NGINX_DIR}/src/http/v2
)
