nodes:
  - table: "{{ ref('dim_customers') }}"
    alias: Customer
    key: customer_id
    labels: [Customer, Party]
    description: A customer.
    properties_except: [segment]

edges:
  - name: Referred
    table: "{{ ref('referrals') }}"
    key: [referrer_id, referred_id]
    source: { node: Customer, on: { referrer_id: customer_id } }
    destination: { node: Customer, on: { referred_id: customer_id } }
    properties: all
