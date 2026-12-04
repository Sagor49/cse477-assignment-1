# Part 2 - DevStack checklist (run this YOURSELF on a separate VM / lab PC)

Do NOT reuse the Part 1 VM. Ubuntu 24.04 VM, min 6 GB RAM / 2 vCPU / 40 GB disk.
Take a screenshot after EVERY step in section 2.2 of the brief - your terminal
prompt or the project name cse477-2023000010055 must be visible.

## Install
1. Create the Ubuntu 24.04 VM, note its IP, RAM and CPU (needed in the report).
2. Clone DevStack, stable/2026.2 branch, as shown in Module 9.
3. Create local.conf:

```
[[local|localrc]]
ADMIN_PASSWORD=secret
DATABASE_PASSWORD=$ADMIN_PASSWORD
RABBIT_PASSWORD=$ADMIN_PASSWORD
SERVICE_PASSWORD=$ADMIN_PASSWORD
HOST_IP=<your-vm-ip>
disable_service tempest
```

4. Run ./stack.sh (30-60 min). When it finishes, take a VM snapshot.

## Use the cloud (screenshot each step)
```bash
source openrc admin admin
openstack service list
openstack compute service list
# Horizon: open http://<vm-ip>/dashboard in your laptop browser and log in

openstack project create cse477-2023000010055
openstack user create --project cse477-2023000010055 --password-prompt <your-username>
openstack role add --project cse477-2023000010055 --user <your-username> member

# As the new user (source that user's openrc / log in as them in Horizon):
openstack network create private-net
openstack subnet create --network private-net --subnet-range 192.168.1.0/24 private-subnet
openstack router create router1
openstack router add subnet router1 private-subnet
openstack router set --external-gateway public router1

openstack security group create web-ssh
openstack security group rule create --proto tcp --dst-port 22 web-ssh
openstack security group rule create --proto icmp web-ssh

openstack keypair create mykey > mykey.pem
chmod 600 mykey.pem

openstack server create --image cirros-0.6.3-x86_64-disk \
  --flavor m1.tiny --network private-net \
  --security-group web-ssh --key-name mykey vm1
openstack floating ip create public
openstack server add floating ip vm1 <floating-ip>

ping <floating-ip>          # run from the DevStack VM
ssh cirros@<floating-ip>
```

## Report answers (write these YOURSELF, 3-5 lines each - brief 2.3)
1. Which OpenStack service did each step use? (Keystone, Glance, Nova,
   Neutron, Placement, Horizon)
2. Match the steps to the IaaS building blocks from Module 2.
3. How could Part 1 run on this OpenStack cloud instead of a VM?
   Name the OpenStack resources you would need.
