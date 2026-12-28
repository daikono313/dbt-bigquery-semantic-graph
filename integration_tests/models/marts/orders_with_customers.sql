select o.*, c.customer_name, c.segment
from {{ ref('fct_orders') }} as o
left join {{ ref('dim_customers') }} as c using (customer_id)
