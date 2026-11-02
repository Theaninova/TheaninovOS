{
  python3,
  writeShellScriptBin,
  strata-src,
}:
let
  py = python3.withPackages (
    ps: with ps; [
      numpy
      jinja2
      regex
      pyyaml
      tqdm
      requests
      pillow
      psutil
    ]
  );
in
writeShellScriptBin "strata-server" ''
  # serve/ is read-only in the store; server.py imports its siblings from the
  # script dir (sys.path[0]) and must not write __pycache__
  export PYTHONDONTWRITEBYTECODE=1
  exec ${py}/bin/python ${strata-src}/serve/server.py "$@"
''
