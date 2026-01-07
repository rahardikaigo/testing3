<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Arus Kas Harian</title>
    <script src="https://cdn.jsdelivr.net/npm/chart.js"></script>
    <script src="https://cdnjs.cloudflare.com/ajax/libs/xlsx/0.18.5/xlsx.full.min.js"></script>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; }
        .container { max-width: 1200px; margin: auto; }
        form { margin-bottom: 20px; padding: 20px; border: 1px solid #ccc; border-radius: 5px; }
        input, select, button { margin: 5px; padding: 8px; }
        table { width: 100%; border-collapse: collapse; margin-top: 20px; }
        th, td { border: 1px solid #ccc; padding: 10px; text-align: left; }
        .chart-container { width: 100%; height: 400px; margin: 20px 0; }
        .total { font-size: 1.2em; font-weight: bold; margin: 10px 0; }
        .filter { margin-bottom: 10px; }
    </style>
</head>
<body>
    <div class="container">
        <h1>Website Arus Kas Harian</h1>
        
        <!-- Form Input Transaksi -->
        <form id="transactionForm">
            <label>Tanggal: <input type="date" id="date" required></label>
            <label>Jenis: 
                <select id="type" required>
                    <option value="pemasukan">Pemasukan</option>
                    <option value="pengeluaran">Pengeluaran</option>
                </select>
            </label>
            <label>Kategori: 
                <select id="category" required>
                    <!-- Kategori akan diisi dinamis berdasarkan jenis -->
                </select>
            </label>
            <label>Jumlah: <input type="number" id="amount" min="0" step="0.01" required></label>
            <label>Keterangan: <input type="text" id="description" placeholder="Isi manual"></label>
            <button type="submit">Tambah Transaksi</button>
        </form>
        
        <!-- Total Saldo -->
        <div class="total">Saldo Saat Ini: Rp <span id="totalBalance">0</span></div>
        
        <!-- Filter History -->
        <div class="filter">
            <label>Filter dari Tanggal: <input type="date" id="filterStart"></label>
            <label>sampai: <input type="date" id="filterEnd"></label>
            <button onclick="filterTransactions()">Filter</button>
            <button onclick="clearFilter()">Hapus Filter</button>
        </div>
        
        <!-- Tabel History -->
        <table id="transactionTable">
            <thead>
                <tr>
                    <th>ID</th>
                    <th>Tanggal</th>
                    <th>Jenis</th>
                    <th>Kategori</th>
                    <th>Jumlah</th>
                    <th>Keterangan</th>
                    <th>Aksi</th>
                </tr>
            </thead>
            <tbody id="transactionBody">
                <!-- Data akan diisi dinamis -->
            </tbody>
        </table>
        
        <!-- Grafik Harian -->
        <h2>Grafik Arus Kas Harian</h2>
        <canvas id="dailyChart" class="chart-container"></canvas>
        
        <!-- Grafik Bulanan -->
        <h2>Grafik Arus Kas Bulanan</h2>
        <canvas id="monthlyChart" class="chart-container"></canvas>
        
        <!-- Tombol Ekspor -->
        <button onclick="exportToExcel()">Ekspor ke Excel</button>
    </div>

    <script>
        // Kategori berdasarkan jenis
        const categories = {
            pemasukan: ['Gaji', 'Pendapatan Lainnya'],
            pengeluaran: ['Makanan/Minuman', 'Ngopi', 'Hiburan', 'Service', 'Lainnya']
        };

        // Update kategori saat jenis berubah
        document.getElementById('type').addEventListener('change', function() {
            const type = this.value;
            const categorySelect = document.getElementById('category');
            categorySelect.innerHTML = '';
            categories[type].forEach(cat => {
                const option = document.createElement('option');
                option.value = cat;
                option.textContent = cat;
                categorySelect.appendChild(option);
            });
        });
        // Trigger awal
        document.getElementById('type').dispatchEvent(new Event('change'));

        // Load data dari localStorage
        let transactions = JSON.parse(localStorage.getItem('transactions')) || [];
        let filteredTransactions = [...transactions];

        // Fungsi untuk render tabel
        function renderTable(data) {
            const tbody = document.getElementById('transactionBody');
            tbody.innerHTML = '';
            data.forEach((t, index) => {
                const row = tbody.insertRow();
                row.insertCell(0).textContent = t.id;
                row.insertCell(1).textContent = t.date;
                row.insertCell(2).textContent = t.type;
                row.insertCell(3).textContent = t.category;
                row.insertCell(4).textContent = 'Rp ' + t.amount.toLocaleString();
                row.insertCell(5).textContent = t.description;
                const actions = row.insertCell(6);
                actions.innerHTML = `<button onclick="editTransaction(${index})">Edit</button> <button onclick="deleteTransaction(${index})">Hapus</button>`;
            });
            updateBalance();
            updateCharts();
        }

        // Update saldo
        function updateBalance() {
            const balance = transactions.reduce((sum, t) => {
                return t.type === 'pemasukan' ? sum + t.amount : sum - t.amount;
            }, 0);
            document.getElementById('totalBalance').textContent = balance.toLocaleString();
        }

        // Tambah transaksi
        document.getElementById('transactionForm').addEventListener('submit', function(e) {
            e.preventDefault();
            const transaction = {
                id: Date.now(),
                date: document.getElementById('date').value,
                type: document.getElementById('type').value,
                category: document.getElementById('category').value,
                amount: parseFloat(document.getElementById('amount').value),
                description: document.getElementById('description').value,
                timestamp: new Date().toISOString()
            };
            transactions.push(transaction);
            localStorage.setItem('transactions', JSON.stringify(transactions));
            filteredTransactions = [...transactions];
            renderTable(filteredTransactions);
            this.reset();
        });

        // Edit transaksi
        function editTransaction(index) {
            const t = transactions[index];
            document.getElementById('date').value = t.date;
            document.getElementById('type').value = t.type;
            document.getElementById('type').dispatchEvent(new Event('change'));
            document.getElementById('category').value = t.category;
            document.getElementById('amount').value = t.amount;
            document.getElementById('description').value = t.description;
            deleteTransaction(index); // Hapus yang lama
        }

        // Hapus transaksi
        function deleteTransaction(index) {
            transactions.splice(index, 1);
            localStorage.setItem('transactions', JSON.stringify(transactions));
            filteredTransactions = [...transactions];
            renderTable(filteredTransactions);
        }

        // Filter transaksi
        function filterTransactions() {
            const start = document.getElementById('filterStart').value;
            const end = document.getElementById('filterEnd').value;
            filteredTransactions = transactions.filter(t => {
                const date = new Date(t.date);
                return (!start || date >= new Date(start)) && (!end || date <= new Date(end));
            });
            renderTable(filteredTransactions);
        }

        function clearFilter() {
            document.getElementById('filterStart').value = '';
            document.getElementById('filterEnd').value = '';
            filteredTransactions = [...transactions];
            renderTable(filteredTransactions);
        }

        // Update grafik
        function updateCharts() {
            // Grafik harian
            const dailyData = {};
            transactions.forEach(t => {
                if (!dailyData[t.date]) dailyData[t.date] = { pemasukan: 0, pengeluaran: 0 };
                dailyData[t.date][t.type] += t.amount;
            });
            const labels = Object.keys(dailyData).sort();
            const income = labels.map(d => dailyData[d].pemasukan);
            const expense = labels.map(d => dailyData[d].pengeluaran);
            new Chart(document.getElementById('dailyChart'), {
                type: 'line',
                data: {
                    labels,
                    datasets: [
                        { label: 'Pemasukan', data: income, borderColor: 'green' },
                        { label: 'Pengeluaran', data: expense, borderColor: 'red' }
                    ]
                }
            });

            // Grafik bulanan
            const monthlyData = {};
            transactions.forEach(t => {
                const month = t.date.slice(0, 7); // YYYY-MM
                if (!monthlyData[month]) monthlyData[month] = { pemasukan: 0, pengeluaran: 0 };
                monthlyData[month][t.type] += t.amount;
            });
            const monthlyLabels = Object.keys(monthlyData).sort();
            const monthlyIncome = monthlyLabels.map(m => monthlyData[m].pemasukan);
            const monthlyExpense = monthlyLabels.map(m => monthlyData[m].pengeluaran);
            new Chart(document.getElementById('monthlyChart'), {
                type: 'bar',
                data: {
                    labels: monthlyLabels,
                    datasets: [
                        { label: 'Pemasukan', data: monthlyIncome, backgroundColor: 'green' },
                        { label: 'Pengeluaran', data: monthlyExpense, backgroundColor: 'red' }
                    ]
                }
            });
        }

        // Ekspor ke Excel
        function exportToExcel() {
            const ws = XLSX.utils.json_to_sheet(filteredTransactions.map(t => ({
                ID: t.id,
                Tanggal: t.date,
                Jenis: t.type,
                Kategori: t.category,
                Jumlah: t.amount,
                Keterangan: t.description
            })));
            const wb = XLSX.utils.book_new();
            XLSX.utils.book_append_sheet(wb, ws, 'Arus Kas');
            XLSX.writeFile(wb, 'arus_kas.xlsx');
        }

        // Render awal
        renderTable(filteredTransactions);
    </script>
</body>
</html>
