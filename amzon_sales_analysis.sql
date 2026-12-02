DROP TABLE IF EXISTS amazon_sales;

CREATE TABLE amazon_sales
(
   index INT,
   order_ID	VARCHAR(30),
   date DATE,	
   status VARCHAR(50),	
   fulfilment VARCHAR(20),	
   sales_channel VARCHAR(20),	
   ship_service_level VARCHAR(30),	
   style VARCHAR(50),	
   sku	VARCHAR(50),
   category	VARCHAR(50),
   size	VARCHAR(20),
   asin	VARCHAR(100),
   courier_status VARCHAR(30),	
   qty	INT,
   currency	VARCHAR(20),
   amount FLOAT,	
   ship_city VARCHAR(150),
   ship_state VARCHAR(150),
   ship_postal_code VARCHAR(20),
   ship_country VARCHAR(10),
   promotion_ids TEXT,
   b2b BOOL,
   fulfilled_by	VARCHAR(50),
   unnamed_22 TEXT

);

SELECT * FROM amazon_sales
WHERE promotion_ids = 'unknown'
LIMIT 10;

---  Data Cleaning ---

-- Drop Unkown Column
ALTER TABLE amazon_sales
DROP COLUMN unnamed_22;

-- Handle null values
UPDATE amazon_sales
SET promotion_ids = 'unknown'
WHERE promotion_ids IS NULL;

--  Explore Data Analysis--

SELECT 
    category,
	COUNT(category)
FROM amazon_sales
GROUP BY category 
ORDER BY 2 DESC;

SELECT
   fulfilment,
   COUNT(*) 
FROM amazon_sales
GROUP BY fulfilment;

SELECT 
    size,
	COUNT(size)
FROM amazon_sales
GROUP BY size
ORDER BY 2 DESC;

SELECT 
   DISTINCT order_id
FROM amazon_sales;

SELECT
   status,
   COUNT(*) 
FROM amazon_sales
GROUP BY status;

--  Canclelation rate on Category
SELECT
   category,
   count(*) AS total_order,
   count(*) filter(WHERE status = 'Cancelled') AS cancelled_order,
   ROUND((count(*) filter(WHERE status = 'Cancelled')*100.0) / COUNT(*),2)AS cncl_rate_pct  
FROM amazon_sales
GROUP BY category
ORDER BY 4 DESC;

--  Total Revenue by Category
SELECT 
   category,
   SUM(amount)  AS net_revenue
FROM amazon_sales
WHERE status NOT IN('Cancelled','Returned')
GROUP BY category
ORDER BY 2 DESC;

--  Total Revenue, Net Revenue, Lost Cancelled Amount
SELECT 
   SUM(amount) As total_revenue,
   SUM(amount) FILTER(WHERE status NOT IN('Cancelled','Returned')) AS net_revenue,
   SUM(amount) FILTER(WHERE status = 'Cancelled') AS lost_cancl_amt
FROM amazon_sales;

 -- Revenue,AOV,Total Qty,Total Order by Category
SELECT 
   category,
   COUNT(DISTINCT order_id) AS total_order,
   SUM(qty) AS total_unit,
   AVG(amount) AS avg_item_value,
   SUM(amount) FILTER(WHERE status != 'Cancelled') AS net_revenue
FROM amazon_sales
GROUP BY category
ORDER BY 5 DESC;

-- Monthly sales and Order Volume
SELECT 
   DATE_TRUNC('month', date):: DATE AS sales_month,
   COUNT(DISTINCT order_id) AS total_order,
   SUM(qty) AS total_unit,
   SUM(amount) FILTER(WHERE status != 'Cancelled') AS net_revenue
FROM amazon_sales
GROUP BY  1
ORDER BY 1 ;

--  Orders by the day of week
SELECT 
   TO_CHAR(date , 'DAY') AS day_of_week,
   EXTRACT(day from date) AS day_num,
   COUNT(DISTINCT order_id) AS total_order,
   SUM(amount) FILTER(WHERE status != 'Cancelled') AS net_revenue
FROM amazon_sales
GROUP BY  1,2
ORDER BY 2 ;

--  Business Analysis

-- Top 10 States by Revenue and Order Volume 

SELECT 
   UPPER(TRIM(ship_state))AS state,
   COUNT(*) AS total_order,
   SUM(qty) AS total_unit,
   SUM(CASE WHEN status != 'Cancelled' THEN COALESCE(amount,0) ELSE 0 END ) AS net_revenue,
   ROUND(SUM
       (CASE WHEN status = 'Cancelled' OR status ILIKE '%Returned%' THEN 1 ELSE 0 END) *100.0 / COUNT(*),2)
    AS cncl_rate_pct ,
	DENSE_RANK()OVER(ORDER BY SUM(COALESCE (amount,0))) AS revenue_rank
FROM amazon_sales
WHERE ship_state IS NOT NULL
GROUP BY 1
HAVING COUNT(*)>=500
ORDER BY 5 DESC

--Does Amazon shipping reduce cancellation rate compared to Merchant fulfilled order?
SELECT
   fulfilment,
   COUNT(*) AS total_order, 
   COUNT(*) FILTER(WHERE status = 'Cancelled') AS cncl_order,
   SUM(CASE WHEN status != 'Cancelled' THEN COALESCE(amount,0) ELSE 0 END ) AS net_revenue,
   ROUND(100.0*(COUNT(*) FILTER(WHERE status = 'Cancelled'))/COUNT(*),2) AS cncl_rate_pct
FROM amazon_sales
GROUP BY fulfilment;

	
--  Does Promo code actually reduce cancellation rate

SELECT 
   b2b AS b2b_order,
   CASE WHEN promotion_ids ='unknown' THEN 'No Promo' ELSE 'Promo Apply' END AS promo_status,
   COUNT(*) AS total_order,
   ROUND(AVG(qty),2) AS avg_unit_per_order,
   -- ROUND(AVG(CASE WHEN status != 'Cancelled' THEN COALESCE(amount,0) ELSE 0 END ),2) AS avg_order_value,
   -- ROUND(AVG(COALESCE(amount,0)),2)  AS avg_order_value,
   ROUND((count(*) filter(WHERE status = 'Cancelled')*100.0) / COUNT(*),2)AS cncl_rate_pct
FROM amazon_sales
GROUP BY b2b,2;
-- ORDER BY 4 DESC;

  
-- Product category genrate the highest net revenue and sizes have high cancellation rate 

SELECT
   category,
   size,
   count(*) AS total_order,
   SUM(CASE WHEN status != 'Cancelled' THEN COALESCE(amount,0) ELSE 0 END ) AS net_revenue,
   ROUND(SUM(CASE WHEN status = 'Cancelled' OR status ILIKE '%Returned%' THEN 1 ELSE 0 END) *100.0 / COUNT(*),2)AS cncl_rate_pct  
FROM amazon_sales
GROUP BY category, size
HAVING COUNT(*)>= 100
ORDER BY 4 DESC;

-- Highest Cancellatio-rate for each month

WITH monthly_rates AS(
SELECT
   category,
   EXTRACT(Month FROM date) AS months,
   count(*) AS total_order,
   SUM(CASE WHEN status != 'Cancelled' THEN COALESCE(amount,0) ELSE 0 END ) AS net_revenue,
   ROUND(SUM
       (CASE WHEN status = 'Cancelled' OR status ILIKE '%Returned%' THEN 1 ELSE 0 END) *100.0 / COUNT(*),2)
    AS cncl_rate_pct ,
	RANK()OVER
	(
	   PARTITION BY EXTRACT(Month FROM date) ORDER BY 
	   ROUND(SUM
       (CASE WHEN status = 'Cancelled' OR status ILIKE '%Returned%' THEN 1 ELSE 0 END) *100.0 / COUNT(*),2)
     )AS rnk
FROM amazon_sales
GROUP BY 1,2 
HAVING COUNT (*)>= 50
)
SELECT months,category, total_order,cncl_rate_pct FROM monthly_rates
WHERE rnk =1
ORDER BY 1;
  
