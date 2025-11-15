# Despliegue automatizado: WordPress de testing en AWS (Terraform + Ansible)

Este repositorio contiene la infraestructura como código (Terraform) y la configuración de servidores (Ansible) para desplegar **un sitio WordPress de testing** en AWS. El objetivo es que con un único comando se cree la VPC, subredes, instancias EC2, grupos de seguridad y se configure Apache/PHP y la base de datos para que WordPress funcione.

---

## Estructura del repositorio

```

Parte3/
├── README.md 
└── deploy.sh               # Script que ejecuta Terraform y Ansible automáticamente
├── ansible/
│ ├── ansible.cfg
│ ├── inventory/
│ │ └── aws_ec2.yml         # Inventario dinámico de AWS
│ ├── playbooks/
│ │ ├── db.yml              # Playbook de configuración de DB
│ │ ├── web.yml             # Playbook de configuración de web
│ │ ├── site.yml            # Playbook principal que integra web + db
│ │ └── validate.yml        # Playbook de validaciones post-deploy
│ └── roles/
│ ├── db/
│ │ ├── defaults/
│ │ │ └── main.yml          # Variables por defecto de DB
│ │ └── tasks/
│ │ └── main.yml            # Tareas del rol DB
│ └── web/
│ ├── handlers/
│ │ └── main.yml            # Handlers del rol web
│ ├── tasks/
│ │ └── main.yml            # Tareas del rol web
│ └── templates/
│ └── wp-config.php.j2      # Plantilla de WordPress
├── Terraform/
│ ├── provider.tf           # Proveedor AWS y región
│ ├── vpc.tf                # VPC, subnets, routing
│ ├── security_groups.tf    # Grupos de seguridad
│ ├── ec2.tf                # Definición de instancias EC2
│ ├── keypair.tf            # Keypair para acceso SSH
│ ├── nat.tf                # NAT gateway (No usadas en este ejercico)
│ ├── variables.tf          # Variables de Terraform
│ ├── outputs.tf            # Outputs de Terraform
└── .gitignore              
```

---

## Requisitos previos

1. Cuenta de AWS con permisos para crear VPC, subredes, EC2, Security Groups, IAM (si usas perfiles), Elastic IP (opcional), y recursos relacionados.
2. AWS CLI configurado (perfil o variables de entorno): `aws configure` o exportar `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_DEFAULT_REGION`.
3. Terraform (recomendado >= 1.0).
4. Ansible (recomendado >= 2.9) y el plugin `amazon.aws`.

---

## Flujo de despliegue (que orquesta `deploy.sh`)

1. `terraform apply -auto-approve` dentro de `terraform/` crea la infraestructura.
2. El script espera a que las instancias estén disponibles (comprobar estado y obtener IPs públicas desde `terraform output`).
3. Se ejecuta `ansible-playbook site.yml` (usando el inventario dinámico `aws_ec2`) que aplica las roles `db` y `web`.
4. Validaciones post-deploy (`ansible-playbook playbooks/validate.yml`).

---

## Terraform (ejemplos y notas)

### Componentes principales que implementar en `Terraform/`:

- **provider.tf**: Configura el provider `aws` (región, profile).  
- **vpc.tf**: Define VPC, subnets públicas, internet gateway y route table pública.  
- **security_groups.tf**: Grupos de seguridad para web y base de datos.  
- **keypair.tf**: Key pair para acceso SSH (`JuanWordpress-key.pem`).  
- **ec2.tf**: Instancias EC2 para web y db (tags `role_web` y `role_db`).  
- **nat.tf**: NAT gateway para subredes privadas (opcional).  
- **variables.tf**: CIDR de VPC, AMIs, instance_type, key_name, región, AZs, etc.  
- **outputs.tf**: IPs públicas de webserver(s), private IP del DB, tags relevantes.  

### Requisitos específicos implementados por Terraform:

- **VPC personalizada**: CIDR elegido `10.0.0.0/16`.  
- **2 subredes públicas** en distintas AZs (`10.0.1.0/24` y `10.0.2.0/24`).  
- **2 EC2 instances mínimo**:  
  - `role_web`: Ubuntu (AMI apropiada, tag `role_web`).  
  - `role_db`: Ubuntu (tag `role_db`).  
- **Security groups**:  
  - `web-sg`: Permite `80/tcp`, `443/tcp` desde `0.0.0.0/0` y `22/tcp` desde `0.0.0.0/0`.  
  - `db-sg`: Permite `3306/tcp` desde `web-sg` (referenciado por ID) y `22/tcp` desde `0.0.0.0/0`.

---

## Ansible (inventario dinámico y roles)

### Inventario dinámico `aws_ec2`

El archivo `ansible.cfg` configura la sección `inventory` para usar el plugin `aws_ec2`. También permite conectar automáticamente por SSH asi como indicar la clave privada generada por Terraform: 
```
[inventory]
enable_plugins = aws_ec2

[defaults]
inventory = ./inventory/aws_ec2.yml
host_key_checking = False
remote_user = ubuntu
private_key_file = ~/.ssh/JuanWordpress-key.pem
roles_path = ./roles:~/.ansible/roles:/usr/share/ansible/roles:/etc/ansible/roles

```

Después, en el archivo `aws_ec2.yml` configuramos el plugin oficial de AWS para inventario dinámico y se añade un filtro para agrupar hosts por etiquetas, lo que genera automáticamente `role_web` y `role_db` sin necesidad de escribir un inventario manual:

```yaml
plugin: aws_ec2
regions:
  - us-west-1
filters:
  instance-state-name: running
  tag:Name: "JuanWordpress-*" #Evita conectarse a otras intancias ya creadas por compañeros en la misma región

keyed_groups:
  - key: tags.role
    prefix: role

hostnames:
  - tag:Name
  - public-ip-address

compose:
  ansible_host: public_ip_address
```

IMPORTANTE: En la parte de Terraform crear tags para las intancias (`role = web`, `role = db`)

### Playbook principal `site.yml`

```yaml
- hosts: role_db
  become: true
  roles:
    - base

- hosts: role_web
  become: true
  vars:
    db_host: "{{ hostvars[ groups['role_db'][0] ].ansible_host if groups['role_db'] | length > 0 else lookup('env','TF_DB_HOST') | default('127.0.0.1') }}"
    # Determinar cuál es la IP del servidor de base de datos porque WordPress necesita conectarse a MySQL.
  roles:
    - web
```

### Rol `database`

- `tasks/main.yml`:
  - Instalar MariaDB/MySQL
  - Asegurar servicio activo y habilitado
  - Crear base de datos y usuario para WordPress

Variables por defecto (`defaults/main.yml`):

```yaml
db_name: wordpress
db_user: wp_user
db_password: wp_pass
db_root_password: rootpass123
```

- `playbooks/db.yml`:

```yaml
---
- name: Configure database server
  hosts: role_db
  become: true
  roles:
    - db
``` 
Aunque ya haya un playbook maestro este me permite ejecutar solo la parte del database en caso de necesitarlo  

### Rol `webserver`

- `playbooks/web.yml`:

```yaml
- name: Configure web servers (install Apache, PHP, WordPress)
  hosts: role_web
  become: true
  gather_facts: true

  vars:
    db_host: "{{ hostvars[ groups['role_db'][0] ].ansible_host if groups['role_db'] | length > 0 else lookup('env','TF_DB_HOST') | default('127.0.0.1') }}"
    # Determinar cuál es la IP del servidor de base de datos porque WordPress necesita conectarse a MySQL.

  roles:
    - web
```    
Aunque ya haya un playbook maestro este me permite ejecutar solo la parte del web server en caso de necesitarlo


- `tasks/main.yml`:
  - Aunque las instancias EC2 usan Ubuntu añadimos un play para comprobar el tipo de servicio. Esto se debe a que si queremos probarlo primero en la maquina local (vagrant1) o cambiamos el AMI habria que intalar `httpd`
  - Instalar Apache y PHP (p.ej. `apache2`, `php`, `php-mysql`) en caso de que sea Ubuntu
  - Instalar Apache y PHP (p.ej. `httpd`, `php`, `php-mysql`) en caso de que sea CentOSS
  - Asegurar que `apache2`/`httpd` esté activo y habilitado. LLamar a un handler que reinicia el webserver
  - Descargar WordPress
  - Copiar plantilla `wp-config.php.j2` usando `template`
  - Configura permisos y ownership de `/var/www/html`.
  

---

## Integración Terraform ↔ Ansible

En esta sección vamos a entender los pasos clave para realizar la integración de Terraform y Ansible.

Empezamos en la parte de Terraform donde lo mas importante es fijarse que las instancias que creamos tengan los tags correspondientes (`role = web`, `role = db`).

Pasamos a la parte de Ansible:

- Comprobamos mediante `ansible-galaxy collection list` que aparece `amazon.aws`, si no esta lo instalamos (`ansible-galaxy collection install amazon.aws`)
- Creamos los archivos `ansible.cfg` y `aws_ec2.yml` definidos anteriormente
- Instalamos las librerias necesarias:
  - `sudo apt install terraform`
  - `sudo apt install awscli`
  - `sudo apt install python3 python3-pip -y`
  - `pip install boto3 botocore` 
- Ejecutamos el comando `aws configure` he introducimos la clave de acceso y la clave privada

Por úlyimo comprobamos que ha funcionado con los siguientes comandos:

- `ansible-inventory --graph`:
Debes ver algo como:

```
@all:
  |--@ungrouped:
  |--@aws_ec2:
  |  |--JuanWordpress-db
  |  |--JuanWordpress-web
  |--@role_db:
  |  |--JuanWordpress-db
  |--@role_web:
  |  |--JuanWordpress-web

```

- `ansible all -m ping`:
Debes ver algo como:

```
JuanWordpress-web | SUCCESS => {
    "ansible_facts": {
        "discovered_interpreter_python": "/usr/bin/python3"
    },
    "changed": false,
    "ping": "pong"
}
JuanWordpress-db | SUCCESS => {
    "ansible_facts": {
        "discovered_interpreter_python": "/usr/bin/python3"
    },
    "changed": false,
    "ping": "pong"
}
```

---

## Script de orquestación `deploy.sh`

Hazlo ejecutable `chmod +x deploy.sh`:

```bash
#!/bin/bash

set -e

echo "Starting full deployment..."

echo "Applying Terraform..."
cd Terraform
terraform apply -auto-approve

echo ">>> Copying new private key into ~/.ssh"
cp JuanWordpress-key.pem ~/.ssh/JuanWordpress-key.pem
chmod 600 ~/.ssh/JuanWordpress-key.pem
echo "Key copied and permissions set."

echo "Waiting 30 seconds for EC2 instances to finish booting..."
sleep 30

echo "Running Ansible with dynamic inventory..."
cd ../ansible
ansible-playbook playbooks/site.yml
cd ..

echo "Deployment completed successfully!"
```

---

## Validaciones y checks

1. **Comprobar que Ansible detecta hosts**:

```bash
cd ansible
ansible-inventory --graph
```

Debes ver algo como:

```
@all:
  |--@ungrouped:
  |--@aws_ec2:
  |  |--JuanWordpress-db
  |  |--JuanWordpress-web
  |--@role_db:
  |  |--JuanWordpress-db
  |--@role_web:
  |  |--JuanWordpress-web

```

2. **Validación:

Ejecuta el playbook `validate.yml` (`ansible-playbook playbooks/validate.yml`) para comprobar las siguientes cosas:

- La web responde HTTP 200.
- El archivo `index.php` existe en `/var/www/html`.
- El servicio Apache está activo y habilitado.
- El puerto 80 está escuchando.
- El servicio MariaDB está activo
- La base de datos de WordPress existe
- El usuario de WordPress existe en la base de datos.

## Limpieza

Para destruir todo:

```bash
cd terraform
terraform destroy -auto-approve
```

---

## Troubleshooting rápido

- `ansible-inventory --graph` no muestra hosts:

  - Verifica que las credenciales AWS estén disponibles para Ansible.
  - Revisa `aws_ec2.yml` y las regiones.
  - Asegúrate de que Terraform haya aplicado tags correctamente (`terraform show` o revisar en AWS Console).

- Ansible no puede conectar por SSH:

  - Comprueba `remote_user` en `ansible.cfg` y que la clave privada esté disponible (`--private-key` si es necesario).
  - Asegúrate de que la keypair fue registrada en EC2 y el archivo `.pem` corresponde.

---

## Ejecución rápida (resumen)

1. Configura AWS credentials y region.
2. `chmod +x deploy.sh`
3. `./deploy.sh`
4. Comprobar con `ansible-inventory --graph` y abrir la IP pública del webserver en el navegador.

---



