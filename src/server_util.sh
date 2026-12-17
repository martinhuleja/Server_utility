#!/bin/bash

# --- CONFIG OPTIONS ---
DEFAULT_SERVER="eva.fit.vutbr.cz"
LOGIN="username"
DEFAULT_MODE="upload"

TIMESTAMP="$(date +%Y%m%d_%H%M)"
UPLOAD_DST_PATH="~/Documents/$TIMESTAMP"
DOWNLOAD_DST_PATH="."

# --- GLOBAL VALUES ---
SERVER="$DEFAULT_SERVER"
MODE="$DEFAULT_MODE"
DST_PATH=$UPLOAD_DST_PATH
UPLOAD_DIR=false

SRC_PATHS=()
SRC_FILES=()
SRC_DIRS=()

# ----- HELP MESSAGE -----
show_help() {
  printf -- "----- UPLOAD TO SERVER UTILITY -----\n"
  printf "> User Guide\n\n"
  printf "Options:\n"
  printf "  -h, --help                         Show this help message.\n"
  printf "  --put, --up, --upload              Switch to upload mode (default).\n"
  printf "  --get, --dl, --download            Switch to download mode.\n"
  printf "  <file>... or -f, --file <file>...  Target specific file(s) fot the transfer.\n"
  printf "  -r, --dir, --directory [dir]...    Target the entire current directory/directories.\n"
  printf "                                       (default: Current directory).\n"
  printf "  -s, --server <server>              Specify target server (default: %s).\n" "$DEFAULT_SERVER"
  printf "                                       Use '-s eva', '-s merlin' or '-s fitkit' for FIT BUT servers.\n"
  printf "  --dst, --destination <path>        Specify the destination folder.\n"
  printf "                                       (default upload: '~/Documents/YYYYMMDD_hhmm)'.\n"
  printf "                                       (default download: Current folder).\n\n"
  printf "Examples:\n"
  printf "  %s -f main.c Makefile\n" "$0"
  printf "  %s -r -s merlin --dst ~/Documents/dir\n" "$0"
  printf "  %s --download -s custom.server.com -f index.html styles.html .\n\n" "$0"
}

# ----- PARSE ARGUMENTS -----
parse_arguments() {
  if [ $# -eq 0 ]; then
    printf "Error: No parameters provided. Use -h to show help message.\n" >&2
    exit 1
  fi

  while [[ $# -gt 0 ]]; do
    case "$1" in
    -h | --help)
      show_help
      exit 0
      ;;
    --put | --up | --upload)
      MODE="upload"
      DST_PATH="$UPLOAD_DST_PATH"
      shift
      ;;
    --get | --dl | --download)
      MODE="download"
      DST_PATH="$DOWNLOAD_DST_PATH"
      shift
      ;;
    -s | --server)
      if [[ -z "$2" || "$2" == -* ]]; then
        printf "Error: Option %s requires a server name.\n" "$1" >&2
        exit 1
      elif [[ "$2" == "eva" ]]; then
        SERVER="eva.fit.vutbr.cz"
      elif [[ "$2" == "merlin" ]]; then
        SERVER="merlin.fit.vutbr.cz"
      elif [[ "$2" == "fitkit" ]]; then
        SERVER="fitkit-build.fit.vutbr.cz"
      elif [[ -n "$2" && "$2" != -* ]]; then
        SERVER="$2"
      fi
      shift 2
      ;;
    -r | --dir | --directory)
      UPLOAD_DIR=true
      shift
      while [[ -n "$1" && "$1" != -* ]]; do
        SRC_DIRS+=("$1")
        shift
      done
      ;;
    --dst | --destination)
      if [[ -z "$2" || "$2" == -* ]]; then
        printf "Error: Option %s requires a destination path.\n" "$1" >&2
        exit 1
      fi
      DST_PATH="$2"
      shift 2
      ;;
    -f | --file)
      opt_name="$1"
      shift
      if [[ -z "$1" || "$1" == -* ]]; then
        printf "Error: Option %s requires a file name.\n" "$opt_name" >&2
        exit 1
      fi
      ;&
    *)
      if [[ "$1" == -* ]]; then
        printf "Error: Unknown option %s. Use -h to show help message.\n" "$1" >&2
        exit 1
      fi
      while [[ -n "$1" && "$1" != -* ]]; do
        SRC_FILES+=("$1")
        shift
      done
      ;;
    esac
  done
}

# ----- VALIDATE UPLOAD -----
validate_upload() {
  normalize_dst_path

  if [ "$UPLOAD_DIR" = true ]; then
    validate_upload_dirs
  else
    validate_upload_files
  fi
}

normalize_dst_path() {
  if [[ "$SERVER" == *"fit.vutbr.cz" || "$SERVER" == *."fit.vut.cz" ]]; then
    if [[ "$DST_PATH" == "$HOME"* ]]; then
      DST_PATH="~${DST_PATH#$HOME}"
    fi
  fi
}

validate_upload_dirs() {
  if [ ${#SRC_DIRS[@]} -eq 0 ]; then
    SRC_PATHS=("$(pwd)")
  else
    for dir in "${SRC_DIRS[@]}"; do
      local current_path="$(pwd)/${dir}"
      if [ ! -d "$current_path" ]; then
        printf "Error: Directory '%s' does not exist.\n" "$dir" >&2
        exit 1
      fi
      SRC_PATHS+=("$current_path")
    done
  fi
}

validate_upload_files() {
  if [ ${#SRC_FILES[@]} -eq 0 ]; then
    printf "Error: Nothing to upload. Use -h to show help message.\n" >&2
    exit 1
  fi

  for file in "${SRC_FILES[@]}"; do
    local current_path="$(pwd)/${file}"

    if [ ! -e "$current_path" ]; then
      printf "Error: File '%s' does not exist in current directory.\n" "$file" >&2
      exit 1
    elif [ -d "$current_path" ]; then
      printf "Error: '%s' is a directory. Use -d to upload directory.\n" "$file" >&2
      exit 1
    fi
    SRC_PATHS+=("$current_path")
  done
}

# ----- VALIDATE DOWNLOAD -----
validate_download() {
  local all_remote_items=("${SRC_FILES[@]}" "${SRC_DIRS[@]}")
  ensure_items_to_download

  for item in "${all_remote_items[@]}"; do
    check_local_overwrite "$item"
    normalize_src_path "$item"
  done
}

ensure_items_to_download() {
  local all_remote_items=("${SRC_FILES[@]}" "${SRC_DIRS[@]}")
  if [ ${#all_remote_items[@]} -eq 0 ]; then
    printf "Error: Nothing to download. Specify remote files or directories using -f or -d.\n" >&2
    exit 1
  fi
}

check_local_overwrite() {
  local target_name="$(basename "$1")"
  local dst_item="${DST_PATH}/${target_name}"

  if [ -e "$dst_item" ]; then
    # Confirmation to overwrite if 'target_name' already exists in '$DST_PATH'
    read -p "Warning: '$target_name' already exists in '$DST_PATH'. Overwrite? [y/N]: " confirm
    if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
      printf "Download aborted.\n" >&2
      exit 1
    fi
  fi
}

normalize_src_path() {
  local item="$1"

  if [[ "$SERVER" == *"fit.vutbr.cz" ]] && [[ "$item" == "$HOME"* ]]; then
    # In case local bash use '~' into -f path
    SRC_PATHS+=("~${item#$HOME}")
  else
    SRC_PATHS+=("$item")
  fi
}

# ----- EXECUTE UPLOAD -----
create_remote_dir() {
  local target="$LOGIN@$SERVER"
  printf "Connecting to %s as %s and creating directory...\n" "$SERVER" "$LOGIN"

  ssh "$target" "mkdir -p $DST_PATH"
  if [ $? -ne 0 ]; then
    printf "Error: Failed to create directory on the remote server.\n" >&2
    exit 1
  fi

  printf "Directory '%s' created.\n" "${DST_PATH}"
}

upload_data() {
  local target="$LOGIN@$SERVER"
  printf "Transfering data to server...\n\n"

  scp -r "${SRC_PATHS[@]}" "${target}:${DST_PATH}/"
  if [ $? -ne 0 ]; then
    printf "Error: Data transfer failed.\n" >&2
    exit 1
  fi

  printf "\nSuccessfully uploaded to '%s@%s: %s'.\n" "$LOGIN" "$SERVER" "${DST_PATH}"
}

# ----- EXECUTE DOWNLOAD -----
create_local_dir() {
  if [ "$DST_PATH" != "." ]; then
    # Check if dir doesn't already exists
    if [ ! -d "$DST_PATH" ]; then
      mkdir -p "$DST_PATH"

      # Check if dir was created
      if [ ! -d "$DST_PATH" ]; then
        printf "Error: Failed to create local directory '%s'.\n" "$DST_PATH" >&2
        exit 1
      fi

      printf "Created local directory '%s'.\n" "$DST_PATH"
    fi
  fi
}

download_data() {
  local target="$LOGIN@$SERVER"
  local scp_sources=()

  for src in "${SRC_PATHS[@]}"; do
    scp_sources+=("${target}:${src}")
  done

  printf "Connecting to %s as %s and transfering data from server...\n\n" "$SERVER" "$LOGIN"

  scp -r "${scp_sources[@]}" "${DST_PATH}/"
  if [ $? -ne 0 ]; then
    printf "Error: Data transfer failed.\n" >&2
    exit 1
  fi

  local display_path="$DST_PATH"
  if [ "$display_path" == "." ]; then
    display_path="$(pwd)"
  fi

  printf "\nSuccessfully downloaded to '%s'.\n" "$display_path"
}

# ----- MAIN -----
main() {
  parse_arguments "$@"

  if [ "$MODE" == "upload" ]; then
    # --- Upload mode ---
    validate_upload
    create_remote_dir
    upload_data

  else
    # --- Download mode ---
    validate_download
    create_local_dir
    download_data
  fi
}

main "$@"
