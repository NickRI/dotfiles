{
  lib,
  rel,
  fetchzip,
  buildKodiAddon,
  ...
}:

buildKodiAddon rec {
  pname = "Russian Language";
  namespace = "resource.language.ru_ru";
  version = "11.0.106";

  src = fetchzip {
    url = "https://mirrors.kodi.tv/addons/${lib.toLower rel}/${namespace}/${namespace}-${version}.zip";
    sha256 = "sha256-QAvxY/cu9ldff46izFsjbOrWMc1hvdRqLmhOXQG7wMI=";
  };

  meta = {
    homepage = "https://kodi.tv/";
    description = "Russian translation for KODI";
    license = lib.licenses.psfl;
    teams = [ lib.teams.kodi ];
  };
}
