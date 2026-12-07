# crypt-pki

`crypt-pki` is a tool for managing certificates and keys inside an encrypted container. It uses Easy-RSA to perform PKI operations and handles opening and closing the container automatically.

The tool must be run as `root`.

The container is stored in a file called `cryptfile`. All commands take the path to this file as their first argument.

For normal PKI operations, `crypt-pki` opens the container, performs the requested operation, and closes the container when finished. Before starting an operation, it also tries to close the container if it is already open. If the container cannot be closed, the operation is aborted and the command exits with code `1`.

Easy-RSA runs in interactive mode when passwords are not supplied through environment variables.

## User helper

The `win/` directory also contains `cert_helper.bat`, a GUI utility for Windows clients. It uses PowerShell to create certificate requests and install certificates and certificate chains. The utility automates routine operations on local files but does not handle their delivery.

## Initializing a new container

```sh
crypt-pki cryptfile --init [--size size] [--url "http://example.com/crl"] [--algo "ALGO:PARAM"] [--digest "DIGEST"]
```

Creates a new encrypted container and initializes a PKI inside it.

The container file must not already exist.

The command copies the Easy-RSA files from `/usr/share/easy-rsa`, prepares the configuration files, and runs `easyrsa init-pki`.

### Options

`--size size`

Sets the size of the ext4 filesystem inside the container, in MiB.

The minimum size is 8 MiB. About 3.5 MiB is available for data; the remaining space is used by the ext4 journal.

The default size is 12 MiB. About 7.3 MiB is available for data.

The container file itself is 16 MiB larger than the filesystem. This additional space is used for the LUKS2 headers.

`--url URL`

Sets the CRL Distribution Point URL that will be included in issued certificates.

Use an HTTP URL, not HTTPS. The web server must return CRL files with the MIME type `application/pkix-crl`.

`--algo ALGO[:PARAM]`

Sets the public-key algorithm and, optionally, its parameters.

Supported values:

- `rsa` or `rsa:2048` — RSA, 2048 bits by default.
- `ec` or `ec:secp384r1` — elliptic-curve cryptography, using the `secp384r1` curve by default.
- `ed` or `ed:ed25519` — EdDSA, using `ed25519` by default.

Other supported key sizes and curves can also be specified.

If this option is omitted, `rsa:2048` is used. If only the algorithm name is specified, its default parameters are used.

`--digest DIGEST`

Sets the message digest algorithm used for signatures.

If this option is omitted, `sha384` is used for RSA and EC.

EdDSA does not use a separate digest algorithm. The configured digest value has no effect when EdDSA is used.

### Result

On success, the command exits with code `0` and prints a single line containing the Base64-encoded container key to stdout.

After initialization, you can edit the configuration files inside the container before creating keys and certificates.

## Internal names

Most PKI operations use an `internalname` to identify a key, request, or certificate.

An `internalname` is a filename without an extension. For example, the corresponding files may be:

- `internalname.key` — private key
- `internalname.req` — certificate request
- `internalname.crt` — certificate

Not all of these files must exist at the same time.

## Managing tls-crypt-v2 keys

`crypt-pki` can create and remove OpenVPN `tls-crypt-v2` keys.

With `tls-crypt-v2`, each client has its own client-specific key. This key is wrapped using a server key and can be used only with the corresponding server key. A client may therefore have several client-specific keys, one for each server it connects to.

### Creating a tls-crypt-v2 key

```sh
crypt-pki cryptfile --newtc2 --internalname internalname [--servertc2 serverinternalname]
```

Creates a new `tls-crypt-v2` key.

If `--servertc2` is omitted, a server key is generated for `internalname`.

If `--servertc2 serverinternalname` is specified, a client-specific key is generated for `internalname`. This client key is wrapped using the existing server key identified by `serverinternalname`.

The corresponding server key must already exist in the PKI. Otherwise, the command fails and exits with code `1`.

The key file is named as follows:

- Server key: `internalname.tc2`
- Client key: `serverinternalname___internalname.tc2`

The file must not already exist.

On success, the command exits with code `0`.

### Removing a tls-crypt-v2 key

```sh
crypt-pki cryptfile --rmtc2 --internalname internalname [--servertc2 serverinternalname]
```

Removes a `tls-crypt-v2` key.

Use the same `--servertc2` value that was used when creating the client key.

The file name is determined by the same rules as for `--newtc2`.

On success, the command exits with code `0`.

## Creating and importing certificate requests

### Creating a new CSR

```sh
crypt-pki cryptfile --newreq [--cn CN] --internalname internalname [--nopass]
```

Creates a new private key and a certificate signing request (CSR).

`--cn CN`

Sets the Common Name (CN) in the certificate request. If omitted, `internalname` is used as the CN.

`--internalname internalname`

Sets the internal name used for the private key and certificate request files.

`--nopass`

Creates the private key without a password.

If this option is omitted, Easy-RSA asks for a password interactively, unless the password is supplied through `EASYRSA_PASSOUT`.

An internal name is considered occupied only when both the corresponding private key and certificate already exist (`.key` and `.crt`). If either file is missing, the name can be used. An existing request file with the same name may therefore be overwritten.

On success, the command exits with code `0`.

### Importing an external CSR

```sh
crypt-pki cryptfile --loadreq --file filename [--internalname internalname]
```

Imports an external certificate request into the PKI.

`--file filename`

Specifies the path to the CSR file.

`--internalname internalname`

Sets the internal name for the imported request. If omitted, the name is determined from the request file.

The command checks whether the internal name is available and prevents existing private keys from being overwritten. An existing request file may be overwritten if there is no corresponding key or certificate.

On success, the command exits with code `0`.

## Signing certificates

### Signing a server certificate

```sh
crypt-pki cryptfile --signserver --internalname internalname [--userid userid]
```

Signs the CSR identified by `internalname` and creates a server certificate.

### Signing a client certificate

```sh
crypt-pki cryptfile --signclient --internalname internalname [--userid userid]
```

Signs the CSR identified by `internalname` and creates a client certificate.

Both commands add the following entries to the certificate's Subject Alternative Name (SAN):

- `DNS` — the CN value from the CSR.
- `rfc822Name` — the value of `userid`. If `--userid` is omitted, `internalname` is used.

The `rfc822Name` value is used as a text identifier. It does not have to be an email address.

For server certificates, the DNS SAN matches the CN. This is important for IPsec server authentication.

For client certificates, the DNS SAN also matches the CN. This is important for strongSwan configurations that use a DNS identity when checking client certificates.

If the CA private key is password-protected, set `EASYRSA_PASSIN` to provide its password in batch mode.

On success, the commands exit with code `0`.

## Certificate information

```sh
crypt-pki cryptfile --info [--internalname internalname | --serial serial]
```

Displays information about a certificate.

The certificate can be identified by its internal name or serial number.

`--serial serial`

Specifies the certificate serial number in hexadecimal format, without separators between bytes. The value is case-insensitive.

For example:

```text
0466a8ce8A193802df863E47F357157a
```

The first output line contains the certificate status:

- `ACTIVE`
- `REVOKED`
- `NOTFOUND`

The certificate information starts on the second line.

All three statuses result in exit code `0`.

## Revoking certificates

```sh
crypt-pki cryptfile --revoke [--internalname internalname | --serial serial] --file crlfile
```

Revokes a certificate and creates an updated Certificate Revocation List (CRL).

The certificate can be identified by its internal name or serial number.

`--file crlfile`

Specifies the path where the updated CRL will be saved. The output file is created outside the encrypted container.

If the CA private key is password-protected, set `EASYRSA_PASSIN` to provide its password in batch mode.

The command attempts to create the CRL even if the revocation operation fails.

The command exits with code `0` when all steps succeed.

## Creating and exporting a CRL

```sh
crypt-pki cryptfile --crl [--file crlfile]
```

Creates or updates the PKI's Certificate Revocation List (CRL).

If `--file crlfile` is specified, the CRL is also copied outside the encrypted container to the given path.

If `--file` is omitted, the CRL remains inside the container.

This is useful when the CRL needs to be published by a local web server or exported as part of another automated process.

If the CA private key is password-protected, set `EASYRSA_PASSIN` to provide its password in batch mode.

On success, the command exits with code `0`.

## OpenVPN configuration templates

### Loading a template

```sh
crypt-pki cryptfile --loadtemplate --file template
```

Loads an OpenVPN configuration template into the container.

The template can later be used to generate configuration files for clients or servers.

Example templates are available in:

```text
/usr/share/crypt-pki/templates
```

On success, the command exits with code `0`.

### Exporting a configuration

```sh
crypt-pki cryptfile --export-config --template tplname --internalname internalname --file configfile [--servertc2 serverinternalname]
```

Creates an OpenVPN configuration file using a previously loaded template.

The command fills in the required certificate and CA data.

`--template tplname`

Specifies the name of the loaded template.

`--internalname internalname`

Identifies the client or server whose files will be used to create the configuration.

`--file configfile`

Specifies the output configuration file.

`--servertc2 serverinternalname`

Optionally selects the client-specific `tls-crypt-v2` key associated with the specified server. The selected client key is used when generating the configuration.

This parameter is optional. Its value is used by `crypt-pki` to select the appropriate key; it is not a template variable.

On success, the command exits with code `0`.

## Exporting certificates and keys

### Exporting a PKCS#12 file

```sh
crypt-pki cryptfile --export-chain --internalname internalname --file chainfile
```

Exports the certificate identified by `internalname`, its private key, and the CA certificate as a PKCS#12 file.

The corresponding private key must exist inside the PKI.

`--file chainfile`

Specifies the output file.

`EASYRSA_PASSOUT` can be used to set the password for the output PKCS#12 file in batch mode.

On success, the command exits with code `0`.

### Exporting a PKCS#7 certificate chain

```sh
crypt-pki cryptfile --export-response --internalname internalname --file chainfile
```

Exports the certificate identified by `internalname` and the CA certificate as a PKCS#7 file.

This file can be used as the response to a CSR previously submitted by a user or client.

The private key is not included. It remains on the user's or client's side.

`--file chainfile`

Specifies the output file.

On success, the command exits with code `0`.

### Exporting a ZIP archive

```sh
crypt-pki cryptfile --export-zip --internalname internalname --file archive [--servertc2 serverinternalname]
```

Exports the certificate identified by `internalname`, its corresponding private key, and the CA certificate into a ZIP archive.

`--file archive`

Specifies the output archive.

`--servertc2 serverinternalname`

If this parameter is specified, the corresponding client-specific `tls-crypt-v2` key is also included in the archive.

The client key must correspond to the specified server key identified by `serverinternalname`.

The server key itself is not included in the archive.

If `--servertc2` is omitted, no `tls-crypt-v2` key is included.

On success, the command exits with code `0`.

## Environment variables

The following environment variables can be used to provide passwords and other settings:

`EASYRSA_PASSIN`

Provides the password used by Easy-RSA to read a password-protected private key, such as the CA key.

`EASYRSA_PASSOUT`

Provides the password used by Easy-RSA when creating password-protected keys or output files.

`CTKEY`

Specifies the encrypted container key.

`SECD`

Contains the path to the mounted container directory. This variable is available to commands executed through `--exec --cmd`.

The password variables use the formats described in `openssl-passphrase-options(1)`.

## Examples

### Creating a container

```sh
ctkey=$(crypt-pki ./cryptfile --init --url "http://example.com/crl") && [ -n "$ctkey" ] && echo "$ctkey" > ./ctkey
```

The container key is saved to the `ctkey` file.

### Creating a CA

The following example uses the same password for reading and writing the CA private key:

```sh
echo "Secret_CA_Password" > "./capwd"

EASYRSA_PASSIN="pass:$(cat ./capwd)" \
EASYRSA_PASSOUT="pass:$(cat ./capwd)" \
CTKEY="$(cat ./ctkey)" \
crypt-pki ./cryptfile --exec --cmd "easy-rsa/easyrsa --req-cn=\"exampleCA\" build-ca"
```

The CA can also be created interactively:

```sh
crypt-pki ./cryptfile --exec --cmd "easy-rsa/easyrsa --req-cn=\"exampleCA\" build-ca"
```

### Creating tls-crypt-v2 keys

Create a server key:

```sh
CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --newtc2 --internalname vpn.example.com
```

Create a client key for that server:

```sh
CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --newtc2 --internalname smith3 --servertc2 vpn.example.com
```

### Creating and importing certificate requests

Create a client request without a password-protected private key:

```sh
CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --newreq --internalname vpn.example.com --nopass
```

Create a request with a custom CN:

```sh
EASYRSA_PASSOUT="pass:1234" CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --newreq --internalname smith2 --cn "user2"
```

Import an external request:

```sh
CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --loadreq --file ./client.req --internalname smith3
```

### Signing certificates

Sign a server certificate:

```sh
EASYRSA_PASSIN="pass:$(cat ./capwd)" CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --signserver --internalname vpn.example.com
```

Sign client certificates:

```sh
EASYRSA_PASSIN="pass:$(cat ./capwd)" CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --signclient --internalname smith2 --userid alice_smith

EASYRSA_PASSIN="pass:$(cat ./capwd)" CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --signclient --internalname smith3 --userid sandra_smith
```

### Checking certificate information

```sh
CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --info --internalname smith3
```

### Revoking a certificate

```sh
EASYRSA_PASSIN="pass:$(cat ./capwd)" CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --revoke --internalname smith2 --file /var/www/crlfile.crl
```

### Loading a template and exporting a configuration

```sh
CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --loadtemplate --file /usr/share/crypt-pki/templates/win-api

CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --export-config --template win-api --internalname smith --file ./config-win.ovpn
```

### Exporting certificates and keys

Export a PKCS#12 file:

```sh
EASYRSA_PASSOUT="pass:12345" CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --export-chain --internalname smith --file ./smith.p12
```

Export a PKCS#7 certificate chain:

```sh
CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --export-response --internalname smith3 --file ./smith3.p7b
```

Export a ZIP archive:

```sh
CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --export-zip --internalname vpn.example.com --file ./server.zip
```

Export a client archive with the `tls-crypt-v2` key associated with a particular server:

```sh
CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --export-zip --internalname smith3 --file ./smith3.zip --servertc2 vpn.example.com
```

### Using `--exec`

Display filesystem usage inside the container:

```sh
CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --exec --cmd "df -h \$SECD"
```

Display non-empty, non-comment lines from the Easy-RSA configuration:

```sh
CTKEY="$(cat ./ctkey)" crypt-pki ./cryptfile --exec --cmd "cat easy-rsa/vars|sed -n '/^[\t ]*#/d;/^[\t ]*$/d;p'"
```

## Advanced container commands

The following commands are intended for manual maintenance and operations that are not covered by the normal PKI commands. They are not required for routine certificate and key management.

### Opening the container

```sh
crypt-pki cryptfile --open
```

Opens the encrypted container and mounts its filesystem in a temporary directory with permissions set to `700`.

The mount point is printed to stdout.

On success, the command exits with code `0`.

### Closing the container

```sh
crypt-pki cryptfile --close
```

Attempts to close the container if it is open.

On success, the command exits with code `0`.

### Running a command inside the container

```sh
crypt-pki cryptfile --exec --cmd "cmdline"
```

Opens the encrypted container and mounts its filesystem in a temporary directory with permissions set to `700`.

If the container cannot be opened, the command is aborted.

The specified command line is then executed using `eval`. The current working directory is set to the container's mount point.

The `SECD` environment variable contains the path to this mount point and can be used in the command line.

After the command finishes, the container is closed.

The command exits with code `0` only if all steps succeed and the executed command also exits with code `0`.

**Warning:** The command is executed through `eval`. Do not pass command strings that contain untrusted input.
